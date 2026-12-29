#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/ps/IOPSKeys.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <dlfcn.h>
#import <libproc.h>
#import <math.h>
#import <signal.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <sys/sysctl.h>
#import <time.h>
#import <unistd.h>

static double MonotonicSeconds(void) {
  return (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9;
}

static void ClampedUsleep(double microseconds) {
  if (!isfinite(microseconds) || microseconds <= 0.0) return;
  long long clamped = llround(microseconds);
  if (clamped <= 0) return;
  if (clamped > 3000000LL) clamped = 3000000LL;
  usleep((useconds_t)clamped);
}

static NSString *SafeTruncateString(NSString *str, NSUInteger maxLen) {
  if (!str || str.length <= maxLen) return str ?: @"";
  if (maxLen == 0) return @"";
  NSRange range = [str rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, maxLen)];
  if (range.length <= maxLen) {
    return [str substringWithRange:range];
  }
  NSRange boundarySeq = [str rangeOfComposedCharacterSequenceAtIndex:maxLen];
  if (boundarySeq.location > 0 && boundarySeq.location <= maxLen) {
    return [str substringToIndex:boundarySeq.location];
  }
  return [str substringWithRange:range];
}

@protocol MeonVDModeProto <NSObject>
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)refreshRate;
@end

@protocol MeonVDSettingsProto <NSObject>
@property (retain, nonatomic) NSArray *modes;
@property (nonatomic) unsigned int hiDPI;
@end

@protocol MeonVDDescriptorProto <NSObject>
@property (retain, nonatomic) dispatch_queue_t queue;
@property (retain, nonatomic) NSString *name;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) CGPoint whitePoint;
@property (nonatomic) CGPoint redPrimary;
@property (nonatomic) CGPoint greenPrimary;
@property (nonatomic) CGPoint bluePrimary;
@property (nonatomic) unsigned int vendorID;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int serialNum;
@property (copy, nonatomic) void (^terminationHandler)(id, id);
@end

@protocol MeonVDProto <NSObject>
@property (readonly, nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@end

typedef CGError (*CGSConfigureDisplayEnabledFn)(CGDisplayConfigRef config, CGDirectDisplayID display, bool enabled);
typedef CFDictionaryRef (*CoreDisplayInfoDictFn)(CGDirectDisplayID display);

static const uint32_t kSyntheticVendorUnknown = 0x756e6b6e; // "unkn"
static const uint32_t kSyntheticModelVirtual  = 0x76697274; // "virt"
static const uint32_t kMeonVendor             = 0x4D45;
static const uint32_t kMeonGuardProduct       = 0x4F4E;
static const uint32_t kMeonRemoteProduct      = 0x4F50;

static CGSConfigureDisplayEnabledFn ResolveConfigureDisplayEnabled(void) {
  static dispatch_once_t onceToken;
  static CGSConfigureDisplayEnabledFn fn = NULL;
  dispatch_once(&onceToken, ^{
    void *skylight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);
    if (skylight) {
      fn = (CGSConfigureDisplayEnabledFn)dlsym(skylight, "CGSConfigureDisplayEnabled");
      if (!fn) fn = (CGSConfigureDisplayEnabledFn)dlsym(skylight, "SLSConfigureDisplayEnabled");
    }
    if (!fn) {
      fn = (CGSConfigureDisplayEnabledFn)dlsym(RTLD_DEFAULT, "CGSConfigureDisplayEnabled");
    }
    if (!fn) {
      fn = (CGSConfigureDisplayEnabledFn)dlsym(RTLD_DEFAULT, "SLSConfigureDisplayEnabled");
    }
  });
  return fn;
}

static CoreDisplayInfoDictFn ResolveCoreDisplayInfoDict(void) {
  static dispatch_once_t onceToken;
  static CoreDisplayInfoDictFn fn = NULL;
  dispatch_once(&onceToken, ^{
    void *coreDisplay = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY);
    if (coreDisplay) {
      fn = (CoreDisplayInfoDictFn)dlsym(coreDisplay, "CoreDisplay_DisplayCreateInfoDictionary");
    }
    if (!fn) {
      fn = (CoreDisplayInfoDictFn)dlsym(RTLD_DEFAULT, "CoreDisplay_DisplayCreateInfoDictionary");
    }
  });
  return fn;
}

static BOOL VirtualDisplayClassesAvailable(void) {
  Class dispClass = NSClassFromString(@"CGVirtualDisplay");
  Class descClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
  Class settClass = NSClassFromString(@"CGVirtualDisplaySettings");
  Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
  if (!dispClass || !descClass || !settClass || !modeClass) {
    return NO;
  }
  if (![dispClass instancesRespondToSelector:@selector(initWithDescriptor:)] ||
      ![dispClass instancesRespondToSelector:@selector(applySettings:)] ||
      ![dispClass instancesRespondToSelector:@selector(displayID)]) {
    return NO;
  }
  if (![descClass instancesRespondToSelector:@selector(setQueue:)] ||
      ![descClass instancesRespondToSelector:@selector(setName:)] ||
      ![descClass instancesRespondToSelector:@selector(setMaxPixelsWide:)] ||
      ![descClass instancesRespondToSelector:@selector(setMaxPixelsHigh:)]) {
    return NO;
  }
  if (![settClass instancesRespondToSelector:@selector(setModes:)] ||
      ![settClass instancesRespondToSelector:@selector(setHiDPI:)]) {
    return NO;
  }
  if (![modeClass instancesRespondToSelector:@selector(initWithWidth:height:refreshRate:)]) {
    return NO;
  }
  return YES;
}

static BOOL ReadIOPMRootDomainBool(CFStringRef key) {
  io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
  if (root == IO_OBJECT_NULL) return NO;
  CFTypeRef prop = IORegistryEntryCreateCFProperty(root, key, kCFAllocatorDefault, 0);
  IOObjectRelease(root);
  if (!prop) return NO;
  id bridged = CFBridgingRelease(prop);
  if ([bridged isKindOfClass:[NSNumber class]]) {
    return [(NSNumber *)bridged boolValue];
  }
  return NO;
}

static BOOL IsClamshellClosed(void) {
  return ReadIOPMRootDomainBool(CFSTR("AppleClamshellState"));
}

static BOOL IsSystemSleepDisabled(void) {
  return ReadIOPMRootDomainBool(CFSTR("SleepDisabled"));
}

static BOOL IsOnACPower(void) {
  CFTypeRef info = IOPSCopyPowerSourcesInfo();
  if (!info) return YES;
  CFStringRef src = IOPSGetProvidingPowerSourceType(info);
  BOOL onAC = (!src) || CFEqual(src, CFSTR(kIOPMACPowerKey));
  CFRelease(info);
  return onAC;
}

static BOOL ProbeUURemoteServerSessionActive(void) {
  CFDictionaryRef assertionsRef = NULL;
  if (IOPMCopyAssertionsByProcess(&assertionsRef) != kIOReturnSuccess || !assertionsRef) {
    return NO;
  }
  NSDictionary *byPid = CFBridgingRelease(assertionsRef);
  char commBuf[256];
  char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
  for (id pidKey in byPid) {
    if (![pidKey isKindOfClass:[NSNumber class]]) continue;
    pid_t pid = (pid_t)[(NSNumber *)pidKey intValue];
    if (pid <= 1) continue;
    BOOL isServer = NO;
    memset(commBuf, 0, sizeof(commBuf));
    if (proc_name(pid, commBuf, sizeof(commBuf)) > 0 && strcmp(commBuf, "UURemoteServer") == 0) {
      isServer = YES;
    }
    if (!isServer && proc_pidpath(pid, pathBuf, sizeof(pathBuf)) > 0) {
      NSString *base = [[NSString stringWithUTF8String:pathBuf] lastPathComponent];
      if ([base isEqualToString:@"UURemoteServer"]) {
        isServer = YES;
      }
    }
    NSArray *list = byPid[pidKey];
    if (![list isKindOfClass:[NSArray class]]) continue;
    for (id item in list) {
      if (![item isKindOfClass:[NSDictionary class]]) continue;
      NSDictionary *d = (NSDictionary *)item;
      BOOL itemIsServer = isServer;
      if (!itemIsServer) {
        NSString *pname = d[@"Process Name"];
        if ([pname isKindOfClass:[NSString class]] && [pname isEqualToString:@"UURemoteServer"]) {
          itemIsServer = YES;
        }
      }
      if (!itemIsServer) continue;
      id atype = d[(NSString *)kIOPMAssertionTypeKey];
      if (![atype isKindOfClass:[NSString class]]) atype = d[@"AssertType"];
      if (![atype isKindOfClass:[NSString class]]) atype = d[@"AssertionTrueType"];
      if ([atype isKindOfClass:[NSString class]] &&
          [(NSString *)atype isEqualToString:(NSString *)kIOPMAssertionTypePreventUserIdleDisplaySleep]) {
        return YES;
      }
    }
  }
  return NO;
}

static void EnsureVirtualDisplaySRGBProfile(CGDirectDisplayID displayID) {
  if (displayID == 0) return;
  typedef CFUUIDRef (*CreateUUIDFn)(CGDirectDisplayID);
  typedef CFDictionaryRef (*CopyDeviceInfoFn)(CFStringRef, CFUUIDRef);
  typedef bool (*SetCustomProfilesFn)(CFStringRef, CFUUIDRef, CFDictionaryRef);

  static void *csHandle = NULL;
  static CreateUUIDFn createUUID = NULL;
  static CopyDeviceInfoFn copyInfo = NULL;
  static SetCustomProfilesFn setCustom = NULL;
  static CFStringRef *displayClassPtr = NULL;
  static CFStringRef *customProfilesKeyPtr = NULL;
  static CFStringRef *defaultProfileIDKeyPtr = NULL;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    csHandle = dlopen("/System/Library/Frameworks/ColorSync.framework/ColorSync", RTLD_LAZY | RTLD_LOCAL);
    if (!csHandle) return;
    createUUID = (CreateUUIDFn)dlsym(csHandle, "CGDisplayCreateUUIDFromDisplayID");
    copyInfo = (CopyDeviceInfoFn)dlsym(csHandle, "ColorSyncDeviceCopyDeviceInfo");
    setCustom = (SetCustomProfilesFn)dlsym(csHandle, "ColorSyncDeviceSetCustomProfiles");
    displayClassPtr = (CFStringRef *)dlsym(csHandle, "kColorSyncDisplayDeviceClass");
    customProfilesKeyPtr = (CFStringRef *)dlsym(csHandle, "kColorSyncCustomProfiles");
    defaultProfileIDKeyPtr = (CFStringRef *)dlsym(csHandle, "kColorSyncDeviceDefaultProfileID");
  });

  if (!createUUID || !copyInfo || !setCustom || !displayClassPtr || !customProfilesKeyPtr || !defaultProfileIDKeyPtr) {
    return;
  }
  CFUUIDRef uuid = createUUID(displayID);
  if (!uuid) return;

  BOOL alreadyBound = NO;
  CFDictionaryRef info = copyInfo(*displayClassPtr, uuid);
  if (info) {
    CFDictionaryRef custom = (CFDictionaryRef)CFDictionaryGetValue(info, *customProfilesKeyPtr);
    if (custom && CFGetTypeID(custom) == CFDictionaryGetTypeID()) {
      if (CFDictionaryGetValue(custom, *defaultProfileIDKeyPtr) != NULL ||
          CFDictionaryGetValue(custom, CFSTR("1")) != NULL) {
        alreadyBound = YES;
      }
    }
    CFRelease(info);
  }

  if (!alreadyBound) {
    NSURL *srgbURL = [NSURL fileURLWithPath:@"/System/Library/ColorSync/Profiles/sRGB Profile.icc" isDirectory:NO];
    if (srgbURL) {
      NSDictionary *payload = @{ (__bridge NSString *)(*defaultProfileIDKeyPtr): srgbURL };
      (void)setCustom(*displayClassPtr, uuid, (__bridge CFDictionaryRef)payload);
    }
  }
  CFRelease(uuid);
}

static NSString *DisplayNameForID(CGDirectDisplayID displayID) {
  static NSMutableDictionary<NSString *, NSString *> *nameCache = nil;
  static dispatch_once_t cacheOnce;
  dispatch_once(&cacheOnce, ^{
    nameCache = [NSMutableDictionary dictionary];
  });

  NSString *cacheKey = [NSString stringWithFormat:@"%u:%u:%u:%u",
    (unsigned int)displayID,
    (unsigned int)CGDisplayVendorNumber(displayID),
    (unsigned int)CGDisplayModelNumber(displayID),
    (unsigned int)CGDisplaySerialNumber(displayID)];
  @synchronized(nameCache) {
    NSString *cached = nameCache[cacheKey];
    if (cached) return cached;
  }

  CoreDisplayInfoDictFn infoFn = ResolveCoreDisplayInfoDict();
  if (infoFn) {
    CFDictionaryRef cfDict = infoFn(displayID);
    if (cfDict) {
      NSDictionary *dict = CFBridgingRelease(cfDict);
      NSDictionary *names = dict[@"DisplayProductName"];
      if ([names isKindOfClass:[NSDictionary class]] && names.count > 0) {
        NSArray<NSString *> *preferred = @[ @"zh_CN", @"en_US", @"en" ];
        for (NSString *lang in preferred) {
          NSString *candidate = names[lang];
          if ([candidate isKindOfClass:[NSString class]]) {
            NSString *trimmed = [candidate stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length > 0) {
              @synchronized(nameCache) { nameCache[cacheKey] = trimmed; }
              return trimmed;
            }
          }
        }
        for (id val in names.allValues) {
          if ([val isKindOfClass:[NSString class]]) {
            NSString *trimmed = [(NSString *)val stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length > 0) {
              @synchronized(nameCache) { nameCache[cacheKey] = trimmed; }
              return trimmed;
            }
          }
        }
      }
    }
  }
  return CGDisplayIsBuiltin(displayID)
    ? @"Built-in Display"
    : [NSString stringWithFormat:@"External Display #%u", (unsigned int)displayID];
}

static BOOL IsVirtualDisplayName(NSString *name) {
  if (!name || name.length == 0) return NO;
  NSString *lower = name.lowercaseString;
  NSArray<NSString *> *markers = @[ @"meonbar", @"meon virtual", @"rc main display", @"rc virtual", @"uudisplay", @"uuyc", @"dsh", @"snug", @"virtual display", @"betterdisplay", @"dummy" ];
  for (NSString *marker in markers) {
    if ([lower containsString:marker]) return YES;
  }
  return NO;
}

static BOOL IsVirtualDisplayID(CGDirectDisplayID did, CGDirectDisplayID ownedID) {
  if (did == 0) return YES;
  if (ownedID != 0 && did == ownedID) return YES;
  if (CGDisplayIsBuiltin(did)) return NO;
  uint32_t vendor = CGDisplayVendorNumber(did);
  uint32_t model = CGDisplayModelNumber(did);
  if (vendor == 0 || vendor == 0xFFFFFFFF || vendor == kSyntheticVendorUnknown) return YES;
  if (model == kSyntheticModelVirtual) return YES;
  if (vendor == kMeonVendor && (model == kMeonGuardProduct || model == kMeonRemoteProduct)) return YES;
  if (vendor == 0x5243u && (model == 0x564Du || model == 0x5644u)) return YES; // 'RC' 'VM'/'VD'
  if (IsVirtualDisplayName(DisplayNameForID(did))) return YES;
  return NO;
}

static NSArray<NSNumber *> *OnlineDisplayIDs(void) {
  uint32_t count = 0;
  if (CGGetOnlineDisplayList(0, NULL, &count) != kCGErrorSuccess || count == 0 || count > 1024) {
    return @[];
  }
  CGDirectDisplayID *buf = (CGDirectDisplayID *)calloc(count, sizeof(CGDirectDisplayID));
  if (!buf) return @[];
  uint32_t actual = 0;
  NSMutableArray<NSNumber *> *list = [NSMutableArray arrayWithCapacity:count];
  if (CGGetOnlineDisplayList(count, buf, &actual) == kCGErrorSuccess && actual <= count) {
    for (uint32_t i = 0; i < actual; i++) {
      [list addObject:@(buf[i])];
    }
  }
  free(buf);
  return list;
}

static NSArray<NSDictionary *> *ListPhysicalDisplays(CGDirectDisplayID ownedVirtualID) {
  NSMutableArray<NSDictionary *> *result = [NSMutableArray array];
  for (NSNumber *num in OnlineDisplayIDs()) {
    CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
    if (IsVirtualDisplayID(did, ownedVirtualID)) continue;
    CGRect bounds = CGDisplayBounds(did);
    CGDisplayModeRef mode = CGDisplayCopyDisplayMode(did);
    size_t w = mode ? CGDisplayModeGetWidth(mode) : (size_t)llround(bounds.size.width);
    size_t h = mode ? CGDisplayModeGetHeight(mode) : (size_t)llround(bounds.size.height);
    if (mode) CGDisplayModeRelease(mode);
    [result addObject:@{
      @"id": @(did),
      @"name": DisplayNameForID(did),
      @"builtin": @(CGDisplayIsBuiltin(did) != 0),
      @"width": @(w),
      @"height": @(h),
      @"active": @(CGDisplayIsActive(did) != 0),
    }];
  }
  return result;
}

static void EmitJSON(NSDictionary *payload) {
  if (!payload) return;
  NSError *err = nil;
  NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&err];
  if (!data || err) return;
  fwrite(data.bytes, 1, data.length, stdout);
  fputc('\n', stdout);
  fflush(stdout);
}

static NSString *NowISOString(void) {
  static NSISO8601DateFormatter *fmt = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    fmt = [[NSISO8601DateFormatter alloc] init];
  });
  return [fmt stringFromDate:[NSDate date]] ?: @"";
}

static BOOL StringContainsControlChars(NSString *s) {
  NSCharacterSet *ctrl = [NSCharacterSet controlCharacterSet];
  for (NSUInteger i = 0; i < s.length; i++) {
    unichar ch = [s characterAtIndex:i];
    if ([ctrl characterIsMember:ch]) return YES;
  }
  return NO;
}

static id CopyAXAttribute(AXUIElementRef el, CFStringRef attr, AXError *outErr) {
  CFTypeRef val = NULL;
  AXError err = AXUIElementCopyAttributeValue(el, attr, &val);
  if (outErr) *outErr = err;
  if (err == kAXErrorSuccess && val) {
    return CFBridgingRelease(val);
  }
  if (val) CFRelease(val);
  return nil;
}

static NSDictionary *ProbeUURemoteSession(void) {
  BOOL overlayPresent = NO;
  CFArrayRef winListRef = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
  if (winListRef) {
    NSArray *winList = CFBridgingRelease(winListRef);
    for (NSDictionary *w in winList) {
      NSString *owner = w[(id)kCGWindowOwnerName];
      if ([owner isKindOfClass:[NSString class]] && [owner isEqualToString:@"UURemoteServer"]) {
        overlayPresent = YES;
        break;
      }
    }
  }

  BOOL serverSessionActive = ProbeUURemoteServerSessionActive();
  NSRunningApplication *uuApp = [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.netease.uuremote"].firstObject;
  BOOL appRunning = (uuApp != nil);
  BOOL accessibilityTrusted = AXIsProcessTrusted();

  if (!accessibilityTrusted || !appRunning) {
    NSString *state = (overlayPresent || serverSessionActive) ? @"connected" : @"disconnected";
    NSString *reason = overlayPresent
      ? @"uu-overlay-present"
      : (serverSessionActive
          ? @"uu-server-assertion"
          : (!appRunning ? @"uu-app-not-running" : @"no-active-uu-session"));
    return @{
      @"state": state,
      @"appRunning": @(appRunning),
      @"overlayPresent": @(overlayPresent),
      @"serverSessionActive": @(serverSessionActive),
      @"mainWindowOpen": @NO,
      @"accessibilityTrusted": @(accessibilityTrusted),
      @"controllers": @[],
      @"reason": reason,
      @"checkedAt": NowISOString(),
    };
  }

  AXUIElementRef appEl = AXUIElementCreateApplication(uuApp.processIdentifier);
  if (!appEl) {
    NSString *state = (overlayPresent || serverSessionActive) ? @"connected" : @"disconnected";
    NSString *reason = overlayPresent
      ? @"uu-overlay-present"
      : (serverSessionActive ? @"uu-server-assertion" : @"no-active-uu-session");
    return @{
      @"state": state,
      @"appRunning": @(appRunning),
      @"overlayPresent": @(overlayPresent),
      @"serverSessionActive": @(serverSessionActive),
      @"mainWindowOpen": @NO,
      @"accessibilityTrusted": @(accessibilityTrusted),
      @"controllers": @[],
      @"reason": reason,
      @"checkedAt": NowISOString(),
    };
  }
  AXUIElementSetMessagingTimeout(appEl, 0.15f);

  double deadline = MonotonicSeconds() + 2.0;
  __block NSInteger budget = 600;
  __block BOOL incomplete = NO;
  __block BOOL controlledSectionVisible = NO;
  NSMutableArray<NSMutableArray<NSString *> *> *rows = [NSMutableArray array];

  AXError winErr = kAXErrorSuccess;
  NSArray *windows = CopyAXAttribute(appEl, kAXWindowsAttribute, &winErr);
  if (![windows isKindOfClass:[NSArray class]] || windows.count == 0) {
    CFRelease(appEl);
    NSString *state = (overlayPresent || serverSessionActive) ? @"connected" : @"disconnected";
    NSString *reason = overlayPresent
      ? @"uu-overlay-present"
      : (serverSessionActive ? @"uu-server-assertion" : @"no-active-uu-session");
    return @{
      @"state": state,
      @"appRunning": @(appRunning),
      @"overlayPresent": @(overlayPresent),
      @"serverSessionActive": @(serverSessionActive),
      @"mainWindowOpen": @NO,
      @"accessibilityTrusted": @(accessibilityTrusted),
      @"controllers": @[],
      @"reason": reason,
      @"checkedAt": NowISOString(),
    };
  }

  CFMutableSetRef seen = CFSetCreateMutable(kCFAllocatorDefault, 0, &kCFTypeSetCallBacks);
  __block void (^visit)(AXUIElementRef, NSInteger, NSInteger);
  __weak __block void (^weakVisit)(AXUIElementRef, NSInteger, NSInteger);
  visit = ^(AXUIElementRef element, NSInteger depth, NSInteger rowIdx) {
    if (!element || depth >= 25) {
      return;
    }
    if (budget <= 0 || MonotonicSeconds() >= deadline) {
      incomplete = YES;
      return;
    }
    if (seen && CFSetContainsValue(seen, element)) return;
    if (seen) CFSetAddValue(seen, element);
    budget -= 1;

    AXError roleErr = kAXErrorSuccess;
    NSString *role = CopyAXAttribute(element, kAXRoleAttribute, &roleErr);
    if (roleErr != kAXErrorSuccess && roleErr != kAXErrorAttributeUnsupported && roleErr != kAXErrorNoValue) {
      incomplete = YES;
    }

    NSInteger curRow = rowIdx;
    if ([role isKindOfClass:[NSString class]] && [role isEqualToString:(NSString *)kAXRowRole]) {
      [rows addObject:[NSMutableArray array]];
      curRow = (NSInteger)rows.count - 1;
    }

    if ([role isKindOfClass:[NSString class]] && [role isEqualToString:(NSString *)kAXStaticTextRole]) {
      AXError valErr = kAXErrorSuccess;
      id val = CopyAXAttribute(element, kAXValueAttribute, &valErr);
      if ([val isKindOfClass:[NSString class]]) {
        NSString *text = (NSString *)val;
        if ([text containsString:@"本机被控"]) {
          controlledSectionVisible = YES;
        }
        if (curRow >= 0 && curRow < (NSInteger)rows.count) {
          [rows[(NSUInteger)curRow] addObject:text];
        }
      }
      // Leaf static text: do not read kAXChildrenAttribute (avoids UU -25200 AX failure)
      return;
    }

    CFIndex childCount = 0;
    AXError countErr = AXUIElementGetAttributeValueCount(element, kAXChildrenAttribute, &childCount);
    if (countErr == kAXErrorSuccess && childCount == 0) {
      return;
    }

    AXError chErr = kAXErrorSuccess;
    NSArray *children = CopyAXAttribute(element, kAXChildrenAttribute, &chErr);
    if (chErr != kAXErrorSuccess && chErr != kAXErrorAttributeUnsupported && chErr != kAXErrorNoValue) {
      incomplete = YES;
    }
    if ([children isKindOfClass:[NSArray class]]) {
      for (id childObj in children) {
        AXUIElementRef child = (__bridge AXUIElementRef)childObj;
        void (^rec)(AXUIElementRef, NSInteger, NSInteger) = weakVisit;
        if (rec) rec(child, depth + 1, curRow);
      }
    }
  };
  weakVisit = visit;

  for (id wObj in windows) {
    visit((__bridge AXUIElementRef)wObj, 0, -1);
  }
  visit = nil;
  if (seen) CFRelease(seen);
  CFRelease(appEl);

  NSMutableArray<NSString *> *controllers = [NSMutableArray array];
  BOOL usableParse = !incomplete && rows.count <= 100;
  if (usableParse) {
    for (NSArray<NSString *> *rowTexts in rows) {
      if (![rowTexts containsObject:@"远程控制"]) continue;
      NSString *foundName = nil;
      for (NSString *t in rowTexts) {
        if (t.length == 0 || [t isEqualToString:@"远程控制"] || [t hasPrefix:@"连接时长"]) continue;
        NSUInteger utf8Len = [t lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (utf8Len > 0 && utf8Len <= 128 && !StringContainsControlChars(t)) {
          foundName = t;
          break;
        }
      }
      if (foundName && ![controllers containsObject:foundName]) {
        [controllers addObject:foundName];
      }
    }
  }

  NSString *state = @"unknown";
  NSString *reason = @"accessibility-read-incomplete";
  if (controllers.count > 0) {
    state = @"connected";
    reason = @"uu-controlled-table";
  } else if (overlayPresent) {
    state = @"connected";
    reason = @"uu-overlay-present";
  } else if (serverSessionActive) {
    state = @"connected";
    reason = @"uu-server-assertion";
  } else if (controlledSectionVisible) {
    state = @"disconnected";
    reason = @"controlled-section-empty";
  } else if (!incomplete) {
    state = @"disconnected";
    reason = @"no-active-uu-session";
  }

  return @{
    @"state": state,
    @"appRunning": @(appRunning),
    @"overlayPresent": @(overlayPresent),
    @"serverSessionActive": @(serverSessionActive),
    @"mainWindowOpen": @YES,
    @"accessibilityTrusted": @(accessibilityTrusted),
    @"controllers": controllers,
    @"reason": reason,
    @"checkedAt": NowISOString(),
  };
}

static NSDictionary *ProbeConflicts(void) {
  BOOL uuDisplayRunning = NO;
  BOOL dshControlRunning = NO;
  pid_t selfPid = getpid();

  for (NSRunningApplication *app in [NSWorkspace sharedWorkspace].runningApplications) {
    NSString *bid = app.bundleIdentifier.lowercaseString ?: @"";
    NSString *loc = app.localizedName.lowercaseString ?: @"";
    if ([bid containsString:@"uudisplay"] || [bid containsString:@"uuyc"] || [loc isEqualToString:@"uudisplay"]) {
      uuDisplayRunning = YES;
    }
  }

  int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
  size_t len = 0;
  if (sysctl(mib, 4, NULL, &len, NULL, 0) == 0 && len > 0) {
    struct kinfo_proc *procs = (struct kinfo_proc *)malloc(len);
    if (procs) {
      if (sysctl(mib, 4, procs, &len, NULL, 0) == 0) {
        size_t count = len / sizeof(struct kinfo_proc);
        char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
        for (size_t i = 0; i < count; i++) {
          pid_t pid = procs[i].kp_proc.p_pid;
          if (pid <= 1 || pid == selfPid) continue;
          const char *comm = procs[i].kp_proc.p_comm;
          if (strcmp(comm, "UUDisplay") == 0) {
            uuDisplayRunning = YES;
          }
          if (proc_pidpath(pid, pathBuf, sizeof(pathBuf)) > 0) {
            NSString *fullPath = [NSString stringWithUTF8String:pathBuf];
            NSString *base = fullPath.lastPathComponent;
            if ([base isEqualToString:@"UUDisplay"]) {
              uuDisplayRunning = YES;
            } else if ([base isEqualToString:@"dsh-virtual-display-control"]) {
              dshControlRunning = YES;
            }
          }
        }
      }
      free(procs);
    }
  }

  return @{
    @"uuDisplayRunning": @(uuDisplayRunning),
    @"dshControlRunning": @(dshControlRunning),
  };
}

static NSDictionary *ImportUUDevicesCommand(void) {
  if (!AXIsProcessTrusted()) {
    return @{
      @"type": @"import-uu",
      @"ok": @NO,
      @"error": @"accessibility-not-authorized",
      @"devices": @[],
    };
  }
  NSRunningApplication *uuApp = [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.netease.uuremote"].firstObject;
  if (!uuApp) {
    return @{
      @"type": @"import-uu",
      @"ok": @NO,
      @"error": @"uu-app-not-running",
      @"devices": @[],
    };
  }

  AXUIElementRef appEl = AXUIElementCreateApplication(uuApp.processIdentifier);
  if (!appEl) {
    return @{
      @"type": @"import-uu",
      @"ok": @NO,
      @"error": @"open-uu-all-devices-page",
      @"devices": @[],
    };
  }
  AXUIElementSetMessagingTimeout(appEl, 0.15f);

  NSArray *windows = CopyAXAttribute(appEl, kAXWindowsAttribute, NULL);
  if (![windows isKindOfClass:[NSArray class]] || windows.count == 0) {
    CFRelease(appEl);
    return @{
      @"type": @"import-uu",
      @"ok": @NO,
      @"error": @"open-uu-all-devices-page",
      @"devices": @[],
    };
  }

  double deadline = MonotonicSeconds() + 2.0;
  __block NSInteger budget = 1200;
  __block NSString *group = nil;
  __block NSString *iconPlatform = nil;
  __block BOOL previousTextWasDevice = NO;
  __block NSString *failCode = nil;
  NSMutableArray<NSMutableDictionary *> *devices = [NSMutableArray array];
  CFMutableSetRef seen = CFSetCreateMutable(kCFAllocatorDefault, 0, &kCFTypeSetCallBacks);

  __block void (^visit)(AXUIElementRef, NSInteger);
  __weak __block void (^weakVisit)(AXUIElementRef, NSInteger);
  visit = ^(AXUIElementRef element, NSInteger depth) {
    if (failCode || !element) return;
    if (depth >= 25) { return; }
    if (budget <= 0 || MonotonicSeconds() >= deadline) { failCode = @"accessibility-read-budget-exceeded"; return; }
    if (seen && CFSetContainsValue(seen, element)) return;
    if (seen) CFSetAddValue(seen, element);
    budget -= 1;

    AXError roleErr = kAXErrorSuccess;
    NSString *role = CopyAXAttribute(element, kAXRoleAttribute, &roleErr);
    if (roleErr != kAXErrorSuccess && roleErr != kAXErrorAttributeUnsupported && roleErr != kAXErrorNoValue) {
      failCode = @"accessibility-read-failed";
      return;
    }

    if ([role isKindOfClass:[NSString class]] && [role isEqualToString:(NSString *)kAXImageRole]) {
      NSString *desc = CopyAXAttribute(element, kAXDescriptionAttribute, NULL);
      if ([desc isKindOfClass:[NSString class]] && [desc hasPrefix:@"icon device"] && [desc containsString:@" 32"]) {
        NSArray<NSString *> *parts = [desc componentsSeparatedByString:@" "];
        iconPlatform = (parts.count >= 3) ? parts[2] : @"";
      } else {
        iconPlatform = nil;
      }
    } else if ([role isKindOfClass:[NSString class]] && [role isEqualToString:(NSString *)kAXStaticTextRole]) {
      id val = CopyAXAttribute(element, kAXValueAttribute, NULL);
      if ([val isKindOfClass:[NSString class]]) {
        NSString *text = [(NSString *)val stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        BOOL prevWasDev = previousTextWasDevice;
        previousTextWasDevice = NO;
        if ([text isEqualToString:@"电脑"]) {
          group = @"computer";
          iconPlatform = nil;
        } else if ([text isEqualToString:@"手机/平板"]) {
          group = @"mobile";
          iconPlatform = nil;
        } else if ([text isEqualToString:@"本机"] && prevWasDev && devices.count > 0) {
          devices.lastObject[@"isSelf"] = @YES;
        } else if (iconPlatform && group && text.length > 0) {
          NSString *clipped = SafeTruncateString(text, 128);
          BOOL exists = NO;
          for (NSDictionary *d in devices) {
            if ([d[@"name"] isEqualToString:clipped]) { exists = YES; break; }
          }
          if (!exists) {
            [devices addObject:[@{
              @"name": clipped,
              @"kind": group,
              @"platform": iconPlatform,
              @"isSelf": @NO,
            } mutableCopy]];
            previousTextWasDevice = YES;
          }
          iconPlatform = nil;
        }
      }
      return;
    }

    NSArray *children = CopyAXAttribute(element, kAXChildrenAttribute, NULL);
    if ([children isKindOfClass:[NSArray class]]) {
      for (id childObj in children) {
        void (^rec)(AXUIElementRef, NSInteger) = weakVisit;
        if (rec) rec((__bridge AXUIElementRef)childObj, depth + 1);
        if (failCode) break;
      }
    }
  };
  weakVisit = visit;

  for (id wObj in windows) {
    visit((__bridge AXUIElementRef)wObj, 0);
    if (failCode) break;
  }
  visit = nil;
  if (seen) CFRelease(seen);
  CFRelease(appEl);

  if (failCode) {
    return @{
      @"type": @"import-uu",
      @"ok": @NO,
      @"error": failCode,
      @"devices": @[],
    };
  }
  if (!group) {
    return @{
      @"type": @"import-uu",
      @"ok": @NO,
      @"error": @"open-uu-all-devices-page",
      @"devices": @[],
    };
  }

  NSMutableArray<NSDictionary *> *filtered = [NSMutableArray array];
  for (NSDictionary *d in devices) {
    if ([d[@"isSelf"] boolValue]) continue;
    [filtered addObject:@{
      @"name": d[@"name"],
      @"kind": d[@"kind"],
      @"platform": d[@"platform"],
    }];
  }
  return @{
    @"type": @"import-uu",
    @"ok": @YES,
    @"devices": filtered,
  };
}

static NSDictionary *ProbeModesCommand(void) {
  [NSApplication sharedApplication];
  NSMutableArray<NSDictionary *> *list = [NSMutableArray array];
  for (NSScreen *screen in [NSScreen screens]) {
    NSNumber *num = screen.deviceDescription[@"NSScreenNumber"];
    if (![num isKindOfClass:[NSNumber class]]) continue;
    CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
    NSRect frame = screen.frame;
    NSRect backing = [screen convertRectToBacking:frame];
    CGDisplayModeRef mode = CGDisplayCopyDisplayMode(did);
    size_t modeW = mode ? CGDisplayModeGetWidth(mode) : (size_t)llround(frame.size.width);
    size_t modeH = mode ? CGDisplayModeGetHeight(mode) : (size_t)llround(frame.size.height);
    size_t pixW = mode ? CGDisplayModeGetPixelWidth(mode) : (size_t)llround(backing.size.width);
    size_t pixH = mode ? CGDisplayModeGetPixelHeight(mode) : (size_t)llround(backing.size.height);
    double refresh = mode ? CGDisplayModeGetRefreshRate(mode) : 60.0;
    if (mode) CGDisplayModeRelease(mode);
    [list addObject:@{
      @"id": @(did),
      @"online": @(CGDisplayIsOnline(did) != 0),
      @"vendorID": @(CGDisplayVendorNumber(did)),
      @"productID": @(CGDisplayModelNumber(did)),
      @"logicalWidth": @(modeW),
      @"logicalHeight": @(modeH),
      @"pixelWidth": @(pixW),
      @"pixelHeight": @(pixH),
      @"backingWidth": @(llround(backing.size.width)),
      @"backingHeight": @(llround(backing.size.height)),
      @"backingScaleFactor": @(screen.backingScaleFactor),
      @"refreshRate": @(refresh > 0 ? refresh : 60.0),
    }];
  }
  return @{
    @"type": @"modes",
    @"displays": list,
  };
}

@interface VirtualDisplayController : NSObject
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) dispatch_queue_t callbackQueue;
@property (nonatomic, strong) dispatch_source_t procSource;
@property (nonatomic, strong) NSMutableArray<dispatch_source_t> *signalSources;

@property (nonatomic, assign) pid_t parentPid;
@property (nonatomic, assign) uint32_t serialSeq;

@property (nonatomic, strong) id virtualDisplay;
@property (nonatomic, assign) CGDirectDisplayID virtualDisplayID;
@property (nonatomic, assign) double activeBornTime;
@property (nonatomic, assign) NSUInteger activeWidth;
@property (nonatomic, assign) NSUInteger activeHeight;
@property (nonatomic, assign) BOOL activeHiDPI;
@property (nonatomic, assign) double activeRefreshRate;
@property (nonatomic, copy) NSString *activeName;
@property (nonatomic, copy) NSString *displayMode; // @"mirror" | @"virtual-only" | @"extended"

@property (nonatomic, assign) BOOL mirrorActive;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *mirroredIDs;

@property (nonatomic, assign) BOOL layoutShifted;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *savedOrigins;
@property (nonatomic, assign) CGDirectDisplayID originalMainID;

@property (nonatomic, assign) BOOL physicalDisabled;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *disabledPhysicalIDs;
@property (nonatomic, assign) CGConfigureOption usedDisableOption;

@property (nonatomic, assign) IOPMAssertionID assertDisplayID;
@property (nonatomic, assign) IOPMAssertionID assertSystemIdleID;
@property (nonatomic, assign) IOPMAssertionID assertSystemSleepID;
@property (nonatomic, assign) BOOL hasAssertDisplay;
@property (nonatomic, assign) BOOL hasAssertSystemIdle;
@property (nonatomic, assign) BOOL hasAssertSystemSleep;

@property (nonatomic, copy) NSString *fallbackReason;
@property (nonatomic, copy) NSString *lastError;
@property (nonatomic, assign) BOOL shuttingDown;
@end

@implementation VirtualDisplayController

- (instancetype)initWithParentPid:(pid_t)parentPid {
  self = [super init];
  if (self) {
    _queue = dispatch_get_main_queue();
    _callbackQueue = dispatch_queue_create("meon.virtual-display.callbacks", DISPATCH_QUEUE_SERIAL);
    _signalSources = [NSMutableArray array];
    _parentPid = parentPid;
    _displayMode = @"mirror";
    _mirroredIDs = [NSMutableArray array];
    _savedOrigins = [NSMutableArray array];
    _disabledPhysicalIDs = [NSMutableArray array];
    _usedDisableOption = kCGConfigureForSession;
    _fallbackReason = @"";
    _lastError = @"";
  }
  return self;
}

- (NSDictionary *)buildStatusPayloadWithReqId:(NSString *)reqId event:(NSString *)event ok:(BOOL)ok error:(NSString *)err {
  BOOL active = (self.virtualDisplay != nil && self.virtualDisplayID != 0 && CGDisplayIsOnline(self.virtualDisplayID) != 0);
  NSMutableDictionary *activeDict = nil;
  if (active) {
    NSUInteger factor = self.activeHiDPI ? 2 : 1;
    activeDict = [@{
      @"id": @(self.virtualDisplayID),
      @"name": self.activeName ?: @"Meon Virtual Display",
      @"width": @(self.activeWidth),
      @"height": @(self.activeHeight),
      @"logicalWidth": @(self.activeWidth / factor),
      @"logicalHeight": @(self.activeHeight / factor),
      @"hiDPI": @(self.activeHiDPI),
      @"refreshRate": @(self.activeRefreshRate > 0 ? self.activeRefreshRate : 60.0),
      @"displayMode": self.displayMode ?: @"mirror",
      @"fallbackReason": self.fallbackReason ?: @"",
      @"main": @(CGMainDisplayID() == self.virtualDisplayID),
      @"mirrorActive": @(self.mirrorActive),
      @"physicalDisabled": @(self.physicalDisabled),
    } mutableCopy];
  }

  NSMutableDictionary *payload = [@{
    @"type": @"status",
    @"ok": @(ok),
    @"supported": @YES,
    @"virtualDisplaySupported": @(VirtualDisplayClassesAvailable()),
    @"clamshellClosed": @(IsClamshellClosed()),
    @"sleepDisabled": @(IsSystemSleepDisabled()),
    @"onAC": @(IsOnACPower()),
    @"fallbackReason": self.fallbackReason ?: @"",
    @"state": active ? @"active" : @"inactive",
    @"displayMode": self.displayMode ?: @"mirror",
    @"activeDisplay": activeDict ?: [NSNull null],
    @"uu": ProbeUURemoteSession(),
    @"conflicts": ProbeConflicts(),
    @"physicalDisplays": ListPhysicalDisplays(self.virtualDisplayID),
    @"lastError": err ?: (self.lastError ?: @""),
  } mutableCopy];
  if (reqId.length > 0) payload[@"reqId"] = reqId;
  if (event.length > 0) payload[@"event"] = event;
  return payload;
}

- (void)emitWithReqId:(NSString *)reqId event:(NSString *)event ok:(BOOL)ok error:(NSString *)err {
  EmitJSON([self buildStatusPayloadWithReqId:reqId event:event ok:ok error:err]);
}

- (void)syncKeepAwake:(BOOL)enable {
  if (enable) {
    if (!self.hasAssertDisplay) {
      IOReturn ret = IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleDisplaySleep,
        kIOPMAssertionLevelOn,
        CFSTR("Meon's Tools: Keep virtual display awake"),
        &_assertDisplayID
      );
      self.hasAssertDisplay = (ret == kIOReturnSuccess);
    }
    if (!self.hasAssertSystemIdle) {
      IOReturn ret = IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleSystemSleep,
        kIOPMAssertionLevelOn,
        CFSTR("Meon's Tools: Prevent idle sleep during remote session"),
        &_assertSystemIdleID
      );
      self.hasAssertSystemIdle = (ret == kIOReturnSuccess);
    }
    if (!self.hasAssertSystemSleep) {
      CFStringRef sysSleepType =
#ifdef kIOPMAssertionTypePreventSystemSleep
        kIOPMAssertionTypePreventSystemSleep;
#else
        CFSTR("PreventSystemSleep");
#endif
      IOReturn ret = IOPMAssertionCreateWithName(
        sysSleepType,
        kIOPMAssertionLevelOn,
        CFSTR("Meon's Tools: Prevent system sleep during virtual-only session"),
        &_assertSystemSleepID
      );
      self.hasAssertSystemSleep = (ret == kIOReturnSuccess);
    }
  } else {
    if (self.hasAssertDisplay) {
      IOPMAssertionRelease(self.assertDisplayID);
      self.hasAssertDisplay = NO;
    }
    if (self.hasAssertSystemIdle) {
      IOPMAssertionRelease(self.assertSystemIdleID);
      self.hasAssertSystemIdle = NO;
    }
    if (self.hasAssertSystemSleep) {
      IOPMAssertionRelease(self.assertSystemSleepID);
      self.hasAssertSystemSleep = NO;
    }
  }
}

- (void)declareUserActivityForRestore {
  IOPMAssertionID actID = 0;
  if (IOPMAssertionDeclareUserActivity(
        CFSTR("Meon's Tools: Restore physical displays"),
        kIOPMUserActiveLocal,
        &actID
      ) == kIOReturnSuccess && actID != 0) {
    IOPMAssertionRelease(actID);
  }
}

- (void)restorePhysicalIfNeeded {
  if (!self.physicalDisabled && self.disabledPhysicalIDs.count == 0) {
    return;
  }

  CGSConfigureDisplayEnabledFn cfgFn = ResolveConfigureDisplayEnabled();
  NSArray<NSNumber *> *targets = [self.disabledPhysicalIDs copy];
  BOOL restoredConfirmed = NO;
  if (cfgFn && targets.count > 0) {
    [self declareUserActivityForRestore];

    CGConfigureOption opts[3] = {
      self.usedDisableOption,
      kCGConfigureForSession,
      kCGConfigureForAppOnly,
    };

    for (int attempt = 0; attempt < 25; attempt++) {
      BOOL allRestored = YES;
      for (NSNumber *num in targets) {
        CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
        CGRect b = CGDisplayBounds(did);
        if (!(CGDisplayIsOnline(did) != 0 && CGDisplayIsActive(did) != 0 && b.size.width > 0.0)) {
          allRestored = NO;
          break;
        }
      }
      if (allRestored) {
        restoredConfirmed = YES;
        break;
      }

      if (attempt % 5 == 0) {
        [self declareUserActivityForRestore];
      }

      CGDisplayConfigRef cfg = NULL;
      if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess && cfg) {
        BOOL stepOK = YES;
        for (NSNumber *num in targets) {
          CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
          if (cfgFn(cfg, did, true) != kCGErrorSuccess) {
            stepOK = NO;
            break;
          }
        }
        CGConfigureOption opt = opts[attempt % 3];
        if (stepOK) {
          CGCompleteDisplayConfiguration(cfg, opt);
        } else {
          CGCancelDisplayConfiguration(cfg);
        }
      }
      ClampedUsleep(400000);
    }
    if (restoredConfirmed) {
      // Allow HDMI/DP physical link & WindowServer routing to stabilize before releasing virtual display
      ClampedUsleep(2000000);
    }
  }

  [self.disabledPhysicalIDs removeAllObjects];
  self.physicalDisabled = NO;
}

- (void)restoreMirrorIfNeeded {
  if (!self.mirrorActive && self.mirroredIDs.count == 0) return;

  NSMutableArray<NSNumber *> *targets = [NSMutableArray array];
  for (NSNumber *num in self.mirroredIDs) {
    CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
    if (CGDisplayIsOnline(did) && CGDisplayMirrorsDisplay(did) == self.virtualDisplayID) {
      [targets addObject:num];
    }
  }
  if (targets.count > 0) {
    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess && cfg) {
      BOOL ok = YES;
      for (NSNumber *num in targets) {
        if (CGConfigureDisplayMirrorOfDisplay(cfg, (CGDirectDisplayID)num.unsignedIntValue, kCGNullDirectDisplay) != kCGErrorSuccess) {
          ok = NO;
          break;
        }
      }
      if (!ok || CGCompleteDisplayConfiguration(cfg, kCGConfigureForAppOnly) != kCGErrorSuccess) {
        if (!ok) CGCancelDisplayConfiguration(cfg);
        CGDisplayConfigRef cfg2 = NULL;
        if (CGBeginDisplayConfiguration(&cfg2) == kCGErrorSuccess && cfg2) {
          for (NSNumber *num in targets) {
            CGConfigureDisplayMirrorOfDisplay(cfg2, (CGDirectDisplayID)num.unsignedIntValue, kCGNullDirectDisplay);
          }
          CGCompleteDisplayConfiguration(cfg2, kCGConfigureForSession);
        }
      }
      ClampedUsleep(350000);
    }
  }

  [self.mirroredIDs removeAllObjects];
  self.mirrorActive = NO;
}

- (void)restoreLayoutIfNeeded {
  if (!self.layoutShifted || self.savedOrigins.count == 0) return;

  CGDisplayConfigRef cfg = NULL;
  if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess && cfg) {
    BOOL ok = YES;
    // Park virtual display away from (0,0) before restoring original primary origin
    if (self.virtualDisplayID != 0 && CGDisplayIsOnline(self.virtualDisplayID)) {
      double rightEdge = 0.0;
      for (NSDictionary *entry in self.savedOrigins) {
        CGDirectDisplayID did = (CGDirectDisplayID)[entry[@"id"] unsignedIntValue];
        double edge = [entry[@"x"] doubleValue] + CGDisplayBounds(did).size.width;
        if (edge > rightEdge) rightEdge = edge;
      }
      if (rightEdge < 100000.0) {
        if (CGConfigureDisplayOrigin(cfg, self.virtualDisplayID, (int32_t)llround(rightEdge), 0) != kCGErrorSuccess) {
          ok = NO;
        }
      }
    }
    if (ok) {
      for (NSDictionary *entry in self.savedOrigins) {
        CGDirectDisplayID did = (CGDirectDisplayID)[entry[@"id"] unsignedIntValue];
        if (!CGDisplayIsOnline(did)) continue;
        int32_t ox = [entry[@"x"] intValue];
        int32_t oy = [entry[@"y"] intValue];
        if (CGConfigureDisplayOrigin(cfg, did, ox, oy) != kCGErrorSuccess) {
          ok = NO;
          break;
        }
      }
    }
    if (!ok || CGCompleteDisplayConfiguration(cfg, kCGConfigureForAppOnly) != kCGErrorSuccess) {
      if (!ok) CGCancelDisplayConfiguration(cfg);
      CGDisplayConfigRef cfg2 = NULL;
      if (CGBeginDisplayConfiguration(&cfg2) == kCGErrorSuccess && cfg2) {
        for (NSDictionary *entry in self.savedOrigins) {
          CGDirectDisplayID did = (CGDirectDisplayID)[entry[@"id"] unsignedIntValue];
          if (!CGDisplayIsOnline(did)) continue;
          CGConfigureDisplayOrigin(cfg2, did, [entry[@"x"] intValue], [entry[@"y"] intValue]);
        }
        CGCompleteDisplayConfiguration(cfg2, kCGConfigureForSession);
      }
    }
    ClampedUsleep(500000);
  }

  [self.savedOrigins removeAllObjects];
  self.originalMainID = 0;
  self.layoutShifted = NO;
}

- (BOOL)makeVirtualDisplayPrimary:(NSArray<NSDictionary *> *)physicals {
  if (self.layoutShifted) {
    return CGMainDisplayID() == self.virtualDisplayID;
  }
  NSMutableArray<NSDictionary *> *origins = [NSMutableArray array];
  for (NSDictionary *p in physicals) {
    CGDirectDisplayID did = (CGDirectDisplayID)[p[@"id"] unsignedIntValue];
    CGPoint origin = CGDisplayBounds(did).origin;
    [origins addObject:@{
      @"id": @(did),
      @"x": @((int32_t)llround(origin.x)),
      @"y": @((int32_t)llround(origin.y)),
    }];
  }
  if (origins.count == 0) return YES;

  CGDirectDisplayID vdID = self.virtualDisplayID;
  CGDirectDisplayID prevMain = CGMainDisplayID();
  CGRect vdBounds = CGDisplayBounds(vdID);
  CGPoint virtOrigin = vdBounds.origin;
  double vdLogicalWidth = CGRectGetWidth(vdBounds);
  if (vdLogicalWidth <= 0.0) {
    NSUInteger factor = self.activeHiDPI ? 2 : 1;
    vdLogicalWidth = (double)(self.activeWidth / factor);
  }
  if (vdLogicalWidth <= 0.0) {
    vdLogicalWidth = 1920.0;
  }
  int32_t shiftWidth = (int32_t)llround(vdLogicalWidth);

  [self.savedOrigins removeAllObjects];
  self.originalMainID = prevMain;
  NSMutableSet<NSNumber *> *recordedIDs = [NSMutableSet setWithCapacity:origins.count];

  BOOL shifted = NO;
  for (int attempt = 0; attempt < 2 && !shifted; attempt++) {
    CGConfigureOption opt = (attempt == 0) ? kCGConfigureForAppOnly : kCGConfigureForSession;
    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess && cfg) {
      BOOL stepOK = (CGConfigureDisplayOrigin(cfg, vdID, 0, 0) == kCGErrorSuccess);
      if (stepOK) {
        for (NSDictionary *entry in origins) {
          NSNumber *idObj = entry[@"id"];
          CGDirectDisplayID did = (CGDirectDisplayID)[idObj unsignedIntValue];
          int32_t nx = (int32_t)llround([entry[@"x"] doubleValue] - virtOrigin.x);
          int32_t ny = (int32_t)llround([entry[@"y"] doubleValue] - virtOrigin.y);
          if (nx == 0 && ny == 0) {
            nx = shiftWidth;
          }
          if (CGConfigureDisplayOrigin(cfg, did, nx, ny) != kCGErrorSuccess) {
            stepOK = NO;
            break;
          }
          if (![recordedIDs containsObject:idObj]) {
            [recordedIDs addObject:idObj];
            [self.savedOrigins addObject:entry];
            self.layoutShifted = YES;
          }
        }
      }
      if (stepOK && CGCompleteDisplayConfiguration(cfg, opt) == kCGErrorSuccess) {
        ClampedUsleep(400000);
        if (CGMainDisplayID() == vdID) {
          shifted = YES;
        }
      } else if (!stepOK) {
        CGCancelDisplayConfiguration(cfg);
      }
    }
  }

  if (!shifted) {
    return NO;
  }
  self.layoutShifted = (self.savedOrigins.count > 0);
  return YES;
}

- (NSString *)normalizeMode:(NSString *)requestedMode {
  if ([requestedMode isEqualToString:@"mirror"]) return @"mirror";
  if ([requestedMode isEqualToString:@"virtual-only"] || [requestedMode isEqualToString:@"blackout-physical"]) {
    return @"virtual-only";
  }
  return @"extended";
}

- (BOOL)applyMirrorToTargets:(NSArray<NSNumber *> *)targets {
  if (targets.count == 0) return NO;

  BOOL alreadyMirrored = self.mirrorActive;
  if (alreadyMirrored) {
    for (NSNumber *num in targets) {
      if (CGDisplayMirrorsDisplay((CGDirectDisplayID)num.unsignedIntValue) != self.virtualDisplayID) {
        alreadyMirrored = NO;
        break;
      }
    }
    if (alreadyMirrored) {
      self.displayMode = @"mirror";
      return YES;
    }
  }

  BOOL mirrored = NO;
  CGConfigureOption attempts[2] = { kCGConfigureForAppOnly, kCGConfigureForSession };
  for (int a = 0; a < 2 && !mirrored; a++) {
    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess && cfg) {
      BOOL cfgOK = YES;
      for (NSNumber *num in targets) {
        if (CGConfigureDisplayMirrorOfDisplay(cfg, (CGDirectDisplayID)num.unsignedIntValue, self.virtualDisplayID) != kCGErrorSuccess) {
          cfgOK = NO;
          break;
        }
      }
      if (cfgOK && CGCompleteDisplayConfiguration(cfg, attempts[a]) == kCGErrorSuccess) {
        ClampedUsleep(350000);
        BOOL verified = YES;
        for (NSNumber *num in targets) {
          if (CGDisplayMirrorsDisplay((CGDirectDisplayID)num.unsignedIntValue) != self.virtualDisplayID) {
            verified = NO;
            break;
          }
        }
        if (verified) mirrored = YES;
      } else if (!cfgOK) {
        CGCancelDisplayConfiguration(cfg);
      }
    }
  }

  if (!mirrored) {
    [self restoreMirrorIfNeeded];
    return NO;
  }

  [self.mirroredIDs setArray:targets];
  self.mirrorActive = YES;
  self.displayMode = @"mirror";
  return YES;
}

- (BOOL)applyDisplayMode:(NSString *)requestedMode outWarning:(NSString **)outWarn {
  NSString *targetMode = [self normalizeMode:requestedMode];
  self.fallbackReason = @"";

  if (!self.virtualDisplay || self.virtualDisplayID == 0 || !CGDisplayIsOnline(self.virtualDisplayID)) {
    if (outWarn) *outWarn = @"虚拟显示器尚未就绪";
    return NO;
  }

  if (![targetMode isEqualToString:@"virtual-only"] && (self.physicalDisabled || self.layoutShifted)) {
    [self restorePhysicalIfNeeded];
    [self restoreLayoutIfNeeded];
    [self syncKeepAwake:NO];
    ClampedUsleep(350000);
  }
  if (![targetMode isEqualToString:@"mirror"] && ![targetMode isEqualToString:@"virtual-only"] && self.mirrorActive) {
    [self restoreMirrorIfNeeded];
    ClampedUsleep(350000);
  }

  if ([targetMode isEqualToString:@"extended"]) {
    self.displayMode = @"extended";
    self.lastError = @"";
    return YES;
  }

  if ([targetMode isEqualToString:@"mirror"]) {
    NSArray<NSDictionary *> *physicals = ListPhysicalDisplays(self.virtualDisplayID);
    NSMutableArray<NSNumber *> *targets = [NSMutableArray array];
    for (NSDictionary *p in physicals) {
      if ([p[@"active"] boolValue]) [targets addObject:p[@"id"]];
    }
    if (targets.count == 0) {
      self.displayMode = @"extended";
      if (outWarn) *outWarn = @"未检测到可镜像的物理显示器，已保持扩展屏模式";
      return NO;
    }

    if (![self applyMirrorToTargets:targets]) {
      self.displayMode = @"extended";
      if (outWarn) *outWarn = @"镜像自适应未生效，已安全回退为扩展屏模式";
      return NO;
    }

    self.lastError = @"";
    return YES;
  }

  // virtual-only: inspect physical displays (including active or currently mirrored slaves)
  NSArray<NSDictionary *> *initialPhysicals = ListPhysicalDisplays(self.virtualDisplayID);
  NSMutableArray<NSNumber *> *guardedTargetIDs = [NSMutableArray array];
  for (NSDictionary *p in initialPhysicals) {
    CGDirectDisplayID pid = (CGDirectDisplayID)[p[@"id"] unsignedIntValue];
    if ([p[@"active"] boolValue] || CGDisplayMirrorsDisplay(pid) == self.virtualDisplayID) {
      [guardedTargetIDs addObject:p[@"id"]];
    }
  }

  // Hard Clamshell Safety Interlock: closed lid + SleepDisabled=0 + <=1 physical display cannot safely disable physical display
  if (IsClamshellClosed() && !IsSystemSleepDisabled() && guardedTargetIDs.count > 0 && guardedTargetIDs.count <= 1) {
    self.fallbackReason = @"clamshell-guard";
    if (![self applyMirrorToTargets:guardedTargetIDs]) {
      [self restoreMirrorIfNeeded];
      self.displayMode = @"extended";
    }
    self.lastError = @"";
    return YES;
  }

  if (self.mirrorActive) {
    [self restoreMirrorIfNeeded];
    ClampedUsleep(350000);
  }

  CGSConfigureDisplayEnabledFn cfgFn = ResolveConfigureDisplayEnabled();
  if (!cfgFn) {
    self.displayMode = @"extended";
    if (outWarn) *outWarn = @"当前系统不支持关闭物理显示器接口，已回退为扩展屏模式";
    return NO;
  }

  NSArray<NSDictionary *> *physicals = ListPhysicalDisplays(self.virtualDisplayID);
  NSMutableArray<NSDictionary *> *activePhysicals = [NSMutableArray array];
  NSMutableArray<NSNumber *> *targetIDs = [NSMutableArray array];
  for (NSDictionary *p in physicals) {
    if ([p[@"active"] boolValue]) {
      [activePhysicals addObject:p];
      [targetIDs addObject:p[@"id"]];
    }
  }

  if (targetIDs.count == 0) {
    self.displayMode = @"virtual-only";
    self.lastError = @"";
    return YES;
  }

  if (self.physicalDisabled) {
    self.displayMode = @"virtual-only";
    return YES;
  }

  // Stage 1: Switch virtual display to Main (0,0) and let UURemote capture settle before disabling physical
  if (![self makeVirtualDisplayPrimary:activePhysicals]) {
    [self restoreLayoutIfNeeded];
    self.displayMode = @"extended";
    if (outWarn) *outWarn = @"未能切换虚拟屏为主屏，已安全回退为扩展屏模式";
    return NO;
  }
  ClampedUsleep(800000);

  // Stage 2: Hold keep-awake assertions before disabling physical monitor
  [self syncKeepAwake:YES];

  // Stage 3: Soft-disable physical display(s) using kCGConfigureForSession first
  BOOL disabled = NO;
  CGConfigureOption chosenOpt = kCGConfigureForSession;
  CGConfigureOption attempts[2] = { kCGConfigureForSession, kCGConfigureForAppOnly };
  for (int a = 0; a < 2 && !disabled; a++) {
    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess && cfg) {
      BOOL stepOK = YES;
      for (NSNumber *num in targetIDs) {
        if (cfgFn(cfg, (CGDirectDisplayID)num.unsignedIntValue, false) != kCGErrorSuccess) {
          stepOK = NO;
          break;
        }
      }
      if (stepOK && CGCompleteDisplayConfiguration(cfg, attempts[a]) == kCGErrorSuccess) {
        ClampedUsleep(350000);
        BOOL allOff = YES;
        for (NSNumber *num in targetIDs) {
          if (CGDisplayIsActive((CGDirectDisplayID)num.unsignedIntValue) != 0) {
            allOff = NO;
            break;
          }
        }
        if (allOff) {
          disabled = YES;
          chosenOpt = attempts[a];
        }
      } else if (!stepOK) {
        CGCancelDisplayConfiguration(cfg);
      }
    }
  }

  if (!disabled) {
    [self.disabledPhysicalIDs setArray:targetIDs];
    self.usedDisableOption = chosenOpt;
    self.physicalDisabled = YES;
    [self restorePhysicalIfNeeded];
    [self restoreLayoutIfNeeded];
    [self syncKeepAwake:NO];
    self.displayMode = @"extended";
    if (outWarn) *outWarn = @"关闭物理显示器未成功，已自动恢复物理屏并回退为扩展屏";
    return NO;
  }

  [self.disabledPhysicalIDs setArray:targetIDs];
  self.usedDisableOption = chosenOpt;
  self.physicalDisabled = YES;
  self.displayMode = @"virtual-only";
  self.lastError = @"";
  return YES;
}

- (void)releaseOwnedDisplay:(id)oldDisp bornAt:(double)bornAt {
  if (!oldDisp) return;
  double elapsed = MonotonicSeconds() - bornAt;
  if (elapsed < 2.5) {
    ClampedUsleep((2.5 - MAX(0.0, elapsed)) * 1000000.0);
  }
  (void)oldDisp; // Released via ARC once caller clears strong ref after settling
}

- (BOOL)destroyActiveVirtualDisplay {
  // Always restore physical displays & original layout BEFORE releasing owned virtualDisplay
  [self restorePhysicalIfNeeded];
  [self restoreMirrorIfNeeded];
  [self restoreLayoutIfNeeded];
  self.fallbackReason = @"";

  id oldDisp = self.virtualDisplay;
  double oldBorn = self.activeBornTime;
  self.virtualDisplay = nil;
  self.virtualDisplayID = 0;
  self.activeWidth = 0;
  self.activeHeight = 0;
  self.activeHiDPI = NO;
  self.activeRefreshRate = 60.0;
  self.activeName = nil;

  if (oldDisp) {
    [self releaseOwnedDisplay:oldDisp bornAt:oldBorn];
    oldDisp = nil;
    ClampedUsleep(150000);
  }
  [self syncKeepAwake:NO];
  return YES;
}

- (BOOL)createOrUpdateWithWidth:(NSUInteger)width
                         height:(NSUInteger)height
                          hiDPI:(BOOL)hiDPI
                    refreshRate:(double)refreshRate
                           name:(NSString *)name
                    displayMode:(NSString *)requestedMode
                       outError:(NSString **)outErr {
  if (!VirtualDisplayClassesAvailable()) {
    if (outErr) *outErr = @"当前 macOS 版本不支持 CGVirtualDisplay";
    return NO;
  }

  NSUInteger w = MIN((NSUInteger)7680, MAX((NSUInteger)640, width));
  NSUInteger h = MIN((NSUInteger)7680, MAX((NSUInteger)640, height));
  if (hiDPI) {
    w &= ~(NSUInteger)1;
    h &= ~(NSUInteger)1;
  }
  double rr = (refreshRate >= 90.0) ? 120.0 : 60.0;
  NSString *cleanName = (name && name.length > 0) ? name : @"Meon Virtual Display";
  cleanName = SafeTruncateString(cleanName, 128);

  // Reuse existing virtual display if resolution/HiDPI/refresh/name match
  if (self.virtualDisplay && self.virtualDisplayID != 0 && CGDisplayIsOnline(self.virtualDisplayID) &&
      self.activeWidth == w && self.activeHeight == h && self.activeHiDPI == hiDPI &&
      fabs(self.activeRefreshRate - rr) < 0.5 && [self.activeName isEqualToString:cleanName]) {
    NSString *modeWarn = nil;
    [self applyDisplayMode:requestedMode outWarning:&modeWarn];
    if (modeWarn && outErr) *outErr = modeWarn;
    return YES;
  }

  // First tear down old physical/mirror/layout cleanly before swapping virtual display
  id prevDisp = self.virtualDisplay;
  double prevBorn = self.activeBornTime;
  if (prevDisp) {
    [self restorePhysicalIfNeeded];
    [self restoreMirrorIfNeeded];
    [self restoreLayoutIfNeeded];
    self.virtualDisplay = nil;
    self.virtualDisplayID = 0;
  }

  Class descClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
  Class dispClass = NSClassFromString(@"CGVirtualDisplay");
  Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
  Class settClass = NSClassFromString(@"CGVirtualDisplaySettings");

  id<MeonVDProto> vd = nil;
  double bornTime = 0.0;
  @try {
    id<MeonVDDescriptorProto> desc = (id<MeonVDDescriptorProto>)[[descClass alloc] init];
    if (!desc) {
      if (prevDisp) [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
      if (outErr) *outErr = @"无法分配虚拟显示器描述符";
      return NO;
    }

    self.serialSeq += 1;
    desc.queue = self.callbackQueue;
    // Keep descriptor name, physical millimeter dimensions, and serialNum invariant so
    // WindowServer's GenerateInternalUUIDForDisplay always reuses one deterministic CFUUID
    // across resolution switches instead of polluting /Library/Caches/ColorSync/com.apple.colorsync.devices.
    desc.name = @"MeonBar Virtual";
    desc.maxPixelsWide = (unsigned int)w;
    desc.maxPixelsHigh = (unsigned int)h;
    if ([desc respondsToSelector:@selector(setSizeInMillimeters:)]) {
      desc.sizeInMillimeters = CGSizeMake(341.0, 242.0);
    }
    if ([desc respondsToSelector:@selector(setWhitePoint:)]) {
      desc.whitePoint = CGPointMake(0.3127, 0.3290);
    }
    if ([desc respondsToSelector:@selector(setRedPrimary:)]) {
      desc.redPrimary = CGPointMake(0.64, 0.33);
    }
    if ([desc respondsToSelector:@selector(setGreenPrimary:)]) {
      desc.greenPrimary = CGPointMake(0.30, 0.60);
    }
    if ([desc respondsToSelector:@selector(setBluePrimary:)]) {
      desc.bluePrimary = CGPointMake(0.15, 0.06);
    }
    if ([desc respondsToSelector:@selector(setVendorID:)]) {
      desc.vendorID = kMeonVendor;
    }
    if ([desc respondsToSelector:@selector(setProductID:)]) {
      desc.productID = kMeonRemoteProduct;
    }
    if ([desc respondsToSelector:@selector(setSerialNum:)]) {
      desc.serialNum = 0x4D425644u; // 'MBVD'
    }
    if ([desc respondsToSelector:@selector(setTerminationHandler:)]) {
      desc.terminationHandler = ^(__unused id d, __unused id info) {};
    }

    vd = [(id<MeonVDProto>)[dispClass alloc] initWithDescriptor:desc];
    bornTime = MonotonicSeconds();
    if (!vd || vd.displayID == 0) {
      if (prevDisp) [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
      if (outErr) *outErr = @"CGVirtualDisplay 创建失败";
      return NO;
    }

    unsigned int factor = hiDPI ? 2u : 1u;
    id mode = [(id<MeonVDModeProto>)[modeClass alloc] initWithWidth:(unsigned int)(w / factor)
                                                             height:(unsigned int)(h / factor)
                                                        refreshRate:rr];
    if (!mode) {
      [self releaseOwnedDisplay:vd bornAt:bornTime];
      if (prevDisp) [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
      if (outErr) *outErr = @"无法初始化虚拟显示器模式";
      return NO;
    }

    id<MeonVDSettingsProto> settings = (id<MeonVDSettingsProto>)[[settClass alloc] init];
    if (!settings) {
      [self releaseOwnedDisplay:vd bornAt:bornTime];
      if (prevDisp) [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
      if (outErr) *outErr = @"无法初始化虚拟显示器配置";
      return NO;
    }
    settings.hiDPI = hiDPI ? 1u : 0u;
    settings.modes = @[ mode ];

    if (![vd applySettings:settings]) {
      [self releaseOwnedDisplay:vd bornAt:bornTime];
      if (prevDisp) [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
      if (outErr) *outErr = @"applySettings 应用分辨率失败";
      return NO;
    }
  } @catch (__unused NSException *exception) {
    if (vd && bornTime > 0.0) [self releaseOwnedDisplay:vd bornAt:bornTime];
    if (prevDisp) [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
    if (outErr) *outErr = @"CGVirtualDisplay 运行时异常";
    return NO;
  }

  // Wait up to 4s for display to come online, then settle 400ms before mutating mirror/layout
  BOOL online = NO;
  for (int i = 0; i < 40; i++) {
    if (CGDisplayIsOnline(vd.displayID) != 0) {
      online = YES;
      break;
    }
    ClampedUsleep(100000);
  }

  if (!online) {
    [self releaseOwnedDisplay:vd bornAt:bornTime];
    if (prevDisp) [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
    if (outErr) *outErr = @"虚拟显示器上线超时";
    return NO;
  }

  ClampedUsleep(400000);
  EnsureVirtualDisplaySRGBProfile(vd.displayID);

  if (prevDisp) {
    [self releaseOwnedDisplay:prevDisp bornAt:prevBorn];
    prevDisp = nil;
  }

  self.virtualDisplay = vd;
  self.virtualDisplayID = vd.displayID;
  self.activeBornTime = bornTime;
  self.activeWidth = w;
  self.activeHeight = h;
  self.activeHiDPI = hiDPI;
  self.activeRefreshRate = rr;
  self.activeName = cleanName;

  NSString *modeWarn = nil;
  [self applyDisplayMode:requestedMode outWarning:&modeWarn];
  if (modeWarn) {
    self.lastError = modeWarn;
  } else {
    self.lastError = @"";
  }
  return YES;
}

- (void)handleCommand:(NSDictionary *)cmdDict {
  if (self.shuttingDown || ![cmdDict isKindOfClass:[NSDictionary class]]) return;
  NSString *cmd = [cmdDict[@"cmd"] isKindOfClass:[NSString class]] ? cmdDict[@"cmd"] : @"";
  NSString *reqId = [cmdDict[@"reqId"] isKindOfClass:[NSString class]] ? cmdDict[@"reqId"] : nil;

  if ([cmd isEqualToString:@"status"]) {
    [self emitWithReqId:reqId event:@"status" ok:YES error:nil];
    return;
  }

  if ([cmd isEqualToString:@"create"]) {
    NSUInteger w = [cmdDict[@"width"] isKindOfClass:[NSNumber class]] ? [cmdDict[@"width"] unsignedIntegerValue] : 2364;
    NSUInteger h = [cmdDict[@"height"] isKindOfClass:[NSNumber class]] ? [cmdDict[@"height"] unsignedIntegerValue] : 1672;
    BOOL hiDPI = [cmdDict[@"hiDPI"] isKindOfClass:[NSNumber class]] ? [cmdDict[@"hiDPI"] boolValue] : YES;
    double rr = [cmdDict[@"refreshRate"] isKindOfClass:[NSNumber class]] ? [cmdDict[@"refreshRate"] doubleValue] : 60.0;
    NSString *name = [cmdDict[@"name"] isKindOfClass:[NSString class]] ? cmdDict[@"name"] : @"Meon Virtual Display";
    NSString *mode = [cmdDict[@"displayMode"] isKindOfClass:[NSString class]] ? cmdDict[@"displayMode"] : @"mirror";

    NSString *err = nil;
    BOOL ok = [self createOrUpdateWithWidth:w height:h hiDPI:hiDPI refreshRate:rr name:name displayMode:mode outError:&err];
    if (!ok) self.lastError = err ?: @"创建失败";
    [self emitWithReqId:reqId event:@"create" ok:ok error:err];
    return;
  }

  if ([cmd isEqualToString:@"set-mode"]) {
    NSString *mode = [cmdDict[@"displayMode"] isKindOfClass:[NSString class]] ? cmdDict[@"displayMode"] : @"mirror";
    NSString *warn = nil;
    BOOL ok = [self applyDisplayMode:mode outWarning:&warn];
    self.lastError = warn ?: @"";
    [self emitWithReqId:reqId event:@"set-mode" ok:ok error:warn];
    return;
  }

  if ([cmd isEqualToString:@"destroy"]) {
    [self destroyActiveVirtualDisplay];
    self.lastError = @"";
    [self emitWithReqId:reqId event:@"destroy" ok:YES error:nil];
    return;
  }

  if ([cmd isEqualToString:@"quit"]) {
    [self shutdownWithReqId:reqId reason:@"quit"];
    return;
  }

  [self emitWithReqId:reqId event:@"unknown" ok:NO error:@"unknown-command"];
}

- (void)shutdownWithReqId:(NSString *)reqId reason:(NSString *)reason {
  if (self.shuttingDown) return;
  self.shuttingDown = YES;

  if (self.procSource) {
    dispatch_source_cancel(self.procSource);
    self.procSource = nil;
  }
  for (dispatch_source_t src in self.signalSources) {
    dispatch_source_cancel(src);
  }
  [self.signalSources removeAllObjects];

  [self destroyActiveVirtualDisplay];
  [self emitWithReqId:reqId event:reason ?: @"shutdown" ok:YES error:nil];
  exit(0);
}

- (void)start {
  __weak typeof(self) weakSelf = self;

  int sigs[3] = { SIGINT, SIGTERM, SIGHUP };
  for (int i = 0; i < 3; i++) {
    signal(sigs[i], SIG_IGN);
    dispatch_source_t sigSrc = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, (uintptr_t)sigs[i], 0, self.queue);
    dispatch_source_set_event_handler(sigSrc, ^{
      [weakSelf shutdownWithReqId:nil reason:@"signal"];
    });
    dispatch_resume(sigSrc);
    [self.signalSources addObject:sigSrc];
  }

  if (self.parentPid > 1) {
    dispatch_source_t procSrc = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)self.parentPid, DISPATCH_PROC_EXIT, self.queue);
    if (procSrc) {
      dispatch_source_set_event_handler(procSrc, ^{
        [weakSelf shutdownWithReqId:nil reason:@"parent-exited"];
      });
      dispatch_resume(procSrc);
      self.procSource = procSrc;
    }
  }

  dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
    char *line = NULL;
    size_t lineCap = 0;
    ssize_t nread = 0;
    while ((nread = getline(&line, &lineCap, stdin)) > 0) {
      @autoreleasepool {
        size_t len = (size_t)nread;
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) {
          len--;
        }
        if (len == 0) continue;
        NSData *lineData = [NSData dataWithBytes:line length:len];
        id parsed = [NSJSONSerialization JSONObjectWithData:lineData options:0 error:nil];
        if ([parsed isKindOfClass:[NSDictionary class]]) {
          NSDictionary *cmdCopy = [(NSDictionary *)parsed copy];
          dispatch_async(self.queue, ^{
            [weakSelf handleCommand:cmdCopy];
          });
        }
      }
    }
    if (line) {
      free(line);
    }
    dispatch_async(self.queue, ^{
      [weakSelf shutdownWithReqId:nil reason:@"stdin-eof"];
    });
  });

  [self emitWithReqId:nil event:@"started" ok:YES error:nil];
}

@end

int main(int argc, const char *argv[]) {
  signal(SIGPIPE, SIG_IGN);
  @autoreleasepool {
    BOOL probeMode = NO;
    BOOL probeModesMode = NO;
    BOOL importUUMode = NO;
    BOOL daemonMode = NO;
    pid_t parentPid = 0;

    for (int i = 1; i < argc; i++) {
      if (strcmp(argv[i], "--probe") == 0) {
        probeMode = YES;
      } else if (strcmp(argv[i], "--probe-modes") == 0) {
        probeModesMode = YES;
      } else if (strcmp(argv[i], "--import-uu") == 0) {
        importUUMode = YES;
      } else if (strcmp(argv[i], "--daemon") == 0) {
        daemonMode = YES;
      } else if (strcmp(argv[i], "--parent-pid") == 0 && i + 1 < argc) {
        parentPid = (pid_t)atoi(argv[++i]);
      }
    }

    if (probeModesMode) {
      EmitJSON(ProbeModesCommand());
      return 0;
    }
    if (importUUMode) {
      EmitJSON(ImportUUDevicesCommand());
      return 0;
    }
    if (probeMode || !daemonMode) {
      EmitJSON(@{
        @"type": @"probe",
        @"supported": @YES,
        @"virtualDisplaySupported": @(VirtualDisplayClassesAvailable()),
        @"clamshellClosed": @(IsClamshellClosed()),
        @"sleepDisabled": @(IsSystemSleepDisabled()),
        @"onAC": @(IsOnACPower()),
        @"fallbackReason": @"",
        @"uu": ProbeUURemoteSession(),
        @"conflicts": ProbeConflicts(),
        @"physicalDisplays": ListPhysicalDisplays(0),
      });
      return 0;
    }

    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [NSApp finishLaunching];

    VirtualDisplayController *controller = [[VirtualDisplayController alloc] initWithParentPid:parentPid];
    [controller start];
    [NSApp run];
  }
  return 0;
}
