#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <dlfcn.h>
#import <math.h>
#import <signal.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <time.h>
#import <unistd.h>

static double MonotonicSeconds(void) {
  return (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9;
}

@protocol MeonVirtualDisplayModeProto <NSObject>
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)refreshRate;
@end

@protocol MeonVirtualDisplaySettingsProto <NSObject>
@property (retain, nonatomic) NSArray *modes;
@property (nonatomic) unsigned int hiDPI;
@end

@protocol MeonVirtualDisplayDescriptorProto <NSObject>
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

@protocol MeonVirtualDisplayProto <NSObject>
@property (readonly, nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@end

typedef CGError (*CGSConfigureDisplayEnabledFn)(CGDisplayConfigRef config, CGDirectDisplayID display, bool enabled);
typedef CFDictionaryRef (*CoreDisplayInfoDictFn)(CGDirectDisplayID display);

static const uint32_t kSyntheticVendorUnknown   = 0x756e6b6e; // "unkn"
static const uint32_t kSyntheticModelVirtual    = 0x76697274; // "virt"
static const uint32_t kMeonVirtualVendor        = 0x4D45;
static const uint32_t kMeonVirtualProduct       = 0x4F4E;
static const uint32_t kMeonRemoteVirtualProduct = 0x4F50;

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

static NSString *DisplayNameForID(CGDirectDisplayID displayID) {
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
            if (trimmed.length > 0) return trimmed;
          }
        }
        for (id val in names.allValues) {
          if ([val isKindOfClass:[NSString class]]) {
            NSString *trimmed = [(NSString *)val stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length > 0) return trimmed;
          }
        }
      }
    }
  }
  return [NSString stringWithFormat:@"External Display #%u", (unsigned int)displayID];
}

static BOOL IsVirtualDisplayName(NSString *name) {
  if (!name || name.length == 0) return NO;
  NSString *lower = name.lowercaseString;
  NSArray<NSString *> *markers = @[ @"meonbar", @"meon virtual", @"uudisplay", @"uuyc", @"dsh", @"snug", @"virtual display", @"betterdisplay", @"dummy" ];
  for (NSString *marker in markers) {
    if ([lower containsString:marker]) return YES;
  }
  return NO;
}

static BOOL IsVirtualDisplayID(CGDirectDisplayID did, CGDirectDisplayID excludedVirtualID) {
  if (did == 0) return NO;
  if (excludedVirtualID != 0 && did == excludedVirtualID) return YES;
  if (CGDisplayIsBuiltin(did)) return NO;
  uint32_t vendor = CGDisplayVendorNumber(did);
  uint32_t model = CGDisplayModelNumber(did);
  if (vendor == 0 || vendor == 0xFFFFFFFF || vendor == kSyntheticVendorUnknown) return YES;
  if (model == kSyntheticModelVirtual) return YES;
  if (vendor == kMeonVirtualVendor && (model == kMeonVirtualProduct || model == kMeonRemoteVirtualProduct)) return YES;
  if (IsVirtualDisplayName(DisplayNameForID(did))) return YES;
  return NO;
}

static BOOL IsPhysicalExternalDisplayID(CGDirectDisplayID did, CGDirectDisplayID excludedVirtualID) {
  if (did == 0 || did == excludedVirtualID) return NO;
  if (CGDisplayIsBuiltin(did)) return NO;
  if (IsVirtualDisplayID(did, excludedVirtualID)) return NO;
  return YES;
}

static NSArray<NSNumber *> *OnlineDisplayIDs(void) {
  uint32_t count = 0;
  if (CGGetOnlineDisplayList(0, NULL, &count) != kCGErrorSuccess || count == 0) {
    return @[];
  }
  CGDirectDisplayID *buf = (CGDirectDisplayID *)calloc(count, sizeof(CGDirectDisplayID));
  if (!buf) return @[];
  uint32_t actual = 0;
  NSMutableArray<NSNumber *> *list = [NSMutableArray arrayWithCapacity:count];
  if (CGGetOnlineDisplayList(count, buf, &actual) == kCGErrorSuccess) {
    for (uint32_t i = 0; i < actual; i++) {
      [list addObject:@(buf[i])];
    }
  }
  free(buf);
  return list;
}

static NSDictionary *DisplayInfoForID(CGDirectDisplayID displayID) {
  CGDisplayModeRef mode = CGDisplayCopyDisplayMode(displayID);
  CGRect bounds = CGDisplayBounds(displayID);
  size_t width = mode ? CGDisplayModeGetWidth(mode) : (size_t)llround(bounds.size.width);
  size_t height = mode ? CGDisplayModeGetHeight(mode) : (size_t)llround(bounds.size.height);
  size_t pixelWidth = mode ? CGDisplayModeGetPixelWidth(mode) : width;
  size_t pixelHeight = mode ? CGDisplayModeGetPixelHeight(mode) : height;
  double refreshRate = mode ? CGDisplayModeGetRefreshRate(mode) : 60.0;
  if (mode) CGDisplayModeRelease(mode);
  if (width == 0) width = 1920;
  if (height == 0) height = 1080;
  if (pixelWidth == 0) pixelWidth = width;
  if (pixelHeight == 0) pixelHeight = height;
  if (refreshRate <= 0.0 || isnan(refreshRate)) refreshRate = 60.0;

  CGSize sizeMM = CGDisplayScreenSize(displayID);
  double mmW = (sizeMM.width > 50.0 && sizeMM.width < 3000.0) ? sizeMM.width : 597.0;
  double mmH = (sizeMM.height > 50.0 && sizeMM.height < 2000.0) ? sizeMM.height : 336.0;

  return @{
    @"id": @(displayID),
    @"name": DisplayNameForID(displayID),
    @"width": @(width),
    @"height": @(height),
    @"pixelWidth": @(pixelWidth),
    @"pixelHeight": @(pixelHeight),
    @"refreshRate": @(refreshRate),
    @"mmWidth": @(mmW),
    @"mmHeight": @(mmH),
    @"active": @(CGDisplayIsActive(displayID) != 0),
  };
}

static NSArray<NSDictionary *> *ListPhysicalExternalDisplays(CGDirectDisplayID excludedVirtualID) {
  NSArray<NSNumber *> *online = OnlineDisplayIDs();
  NSMutableArray<NSDictionary *> *result = [NSMutableArray array];
  for (NSNumber *num in online) {
    CGDirectDisplayID d = (CGDirectDisplayID)num.unsignedIntValue;
    if (!IsPhysicalExternalDisplayID(d, excludedVirtualID)) continue;
    CGDirectDisplayID mirrorTarget = CGDisplayMirrorsDisplay(d);
    if (mirrorTarget != kCGNullDirectDisplay && IsVirtualDisplayID(mirrorTarget, excludedVirtualID)) {
      continue;
    }
    [result addObject:DisplayInfoForID(d)];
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

@interface MeonBlackoutPanel : NSPanel
@end

@implementation MeonBlackoutPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface DisplayGuardController : NSObject
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) dispatch_queue_t vdQueue;
@property (nonatomic, strong) dispatch_source_t pollTimer;
@property (nonatomic, strong) dispatch_source_t procSource;
@property (nonatomic, strong) NSMutableArray<dispatch_source_t> *signalSources;
@property (nonatomic, strong) id screenParamsObserver;

@property (nonatomic, assign) pid_t parentPid;
@property (nonatomic, assign) double thresholdSeconds;
@property (nonatomic, copy) NSString *configuredMode;
@property (nonatomic, assign) BOOL keepAwake;

@property (nonatomic, copy) NSString *state; // @"monitoring" | @"blanked"
@property (nonatomic, copy) NSString *effectiveMode; // @"" | @"soft-disconnect" | @"blackout"
@property (nonatomic, copy) NSString *fallbackReason;
@property (nonatomic, copy) NSString *lastError;

@property (nonatomic, assign) double lastMouseActivityTime;
@property (nonatomic, assign) double blankGraceUntil;
@property (nonatomic, assign) double autoWakeDeadline;
@property (nonatomic, assign) double lastStatusEmitTime;
@property (nonatomic, assign) NSUInteger sleepNowGeneration;

@property (nonatomic, assign) BOOL hasPrevSample;
@property (nonatomic, assign) CGPoint prevMousePos;
@property (nonatomic, assign) double prevMinMouseAge;
@property (nonatomic, assign) double prevMinKeyAge;

@property (nonatomic, strong) NSMutableArray<NSNumber *> *disabledDisplayIDs;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *blankedDisplayIDs;
@property (nonatomic, strong) NSMutableArray<NSWindow *> *shieldWindows;
@property (nonatomic, assign) CGConfigureOption usedConfigureOption;
@property (nonatomic, strong) id virtualDisplay;
@property (nonatomic, assign) CGDirectDisplayID virtualDisplayID;

@property (nonatomic, assign) IOPMAssertionID assertDisplayID;
@property (nonatomic, assign) IOPMAssertionID assertSystemIdleID;
@property (nonatomic, assign) IOPMAssertionID assertSystemSleepID;
@property (nonatomic, assign) BOOL hasAssertDisplay;
@property (nonatomic, assign) BOOL hasAssertSystemIdle;
@property (nonatomic, assign) BOOL hasAssertSystemSleep;
@property (nonatomic, assign) BOOL shuttingDown;
@end

@implementation DisplayGuardController

- (instancetype)initWithParentPid:(pid_t)parentPid
                      idleSeconds:(double)idleSeconds
                             mode:(NSString *)mode
                        keepAwake:(BOOL)keepAwake {
  self = [super init];
  if (self) {
    _queue = dispatch_get_main_queue();
    _vdQueue = dispatch_queue_create("local.meon.display-guard.vd", DISPATCH_QUEUE_SERIAL);
    _signalSources = [NSMutableArray array];
    _parentPid = parentPid;
    _thresholdSeconds = MAX(10.0, MIN(3600.0, idleSeconds));
    _configuredMode = ([mode isEqualToString:@"soft-disconnect"]) ? @"soft-disconnect" : @"blackout";
    _keepAwake = keepAwake;
    _state = @"monitoring";
    _effectiveMode = @"";
    _fallbackReason = @"";
    _lastError = @"";
    _lastMouseActivityTime = MonotonicSeconds();
    _blankGraceUntil = 0;
    _autoWakeDeadline = 0;
    _lastStatusEmitTime = 0;
    _sleepNowGeneration = 0;
    _disabledDisplayIDs = [NSMutableArray array];
    _blankedDisplayIDs = [NSMutableArray array];
    _shieldWindows = [NSMutableArray array];
    _usedConfigureOption = kCGConfigureForAppOnly;
  }
  return self;
}

- (void)sampleInputStatePoint:(CGPoint *)outPoint minMouseAge:(double *)outMouseAge minKeyAge:(double *)outKeyAge {
  CGPoint pos = CGPointZero;
  CGEventRef ev = CGEventCreate(NULL);
  if (ev) {
    pos = CGEventGetLocation(ev);
    CFRelease(ev);
  } else if (self.hasPrevSample) {
    pos = self.prevMousePos;
  }

  static const CGEventType mouseTypes[] = {
    kCGEventMouseMoved,
    kCGEventLeftMouseDown,
    kCGEventRightMouseDown,
    kCGEventLeftMouseDragged,
    kCGEventRightMouseDragged,
    kCGEventOtherMouseDown,
    kCGEventScrollWheel,
  };
  double minMouseAge = 1e9;
  for (size_t i = 0; i < sizeof(mouseTypes) / sizeof(mouseTypes[0]); i++) {
    double age = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState, mouseTypes[i]);
    if (age >= 0.0 && age < minMouseAge) {
      minMouseAge = age;
    }
  }

  static const CGEventType keyTypes[] = {
    kCGEventKeyDown,
    kCGEventKeyUp,
    kCGEventFlagsChanged,
  };
  double minKeyAge = 1e9;
  for (size_t i = 0; i < sizeof(keyTypes) / sizeof(keyTypes[0]); i++) {
    double keyAge = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState, keyTypes[i]);
    if (keyAge >= 0.0 && keyAge < minKeyAge) {
      minKeyAge = keyAge;
    }
  }

  if (outPoint) *outPoint = pos;
  if (outMouseAge) *outMouseAge = minMouseAge;
  if (outKeyAge) *outKeyAge = minKeyAge;
}

- (void)reanchorInputSample {
  CGPoint pos = CGPointZero;
  double mouseAge = 1e9;
  double keyAge = 1e9;
  [self sampleInputStatePoint:&pos minMouseAge:&mouseAge minKeyAge:&keyAge];
  self.prevMousePos = pos;
  self.prevMinMouseAge = mouseAge;
  self.prevMinKeyAge = keyAge;
  self.hasPrevSample = YES;
}

- (void)detectInputActivityMouseMoved:(BOOL *)outMouseMoved keyPressed:(BOOL *)outKeyPressed {
  CGPoint pos = CGPointZero;
  double minMouseAge = 1e9;
  double minKeyAge = 1e9;
  [self sampleInputStatePoint:&pos minMouseAge:&minMouseAge minKeyAge:&minKeyAge];

  if (!self.hasPrevSample) {
    self.prevMousePos = pos;
    self.prevMinMouseAge = minMouseAge;
    self.prevMinKeyAge = minKeyAge;
    self.hasPrevSample = YES;
    if (outMouseMoved) *outMouseMoved = NO;
    if (outKeyPressed) *outKeyPressed = NO;
    return;
  }

  double dist = hypot(pos.x - self.prevMousePos.x, pos.y - self.prevMousePos.y);
  BOOL mouseAgeDropped = (minMouseAge < self.prevMinMouseAge - 0.05) || (minMouseAge < 0.30 && self.prevMinMouseAge >= 0.30);
  BOOL keyAgeDropped = (minKeyAge < self.prevMinKeyAge - 0.05) || (minKeyAge < 0.30 && self.prevMinKeyAge >= 0.30);

  self.prevMousePos = pos;
  self.prevMinMouseAge = minMouseAge;
  self.prevMinKeyAge = minKeyAge;

  if (outMouseMoved) *outMouseMoved = (dist >= 2.0) || mouseAgeDropped;
  if (outKeyPressed) *outKeyPressed = keyAgeDropped;
}

- (void)syncKeepAwakeAssertions {
  if (self.keepAwake) {
    if (!self.hasAssertDisplay) {
      IOReturn ret = IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleDisplaySleep,
        kIOPMAssertionLevelOn,
        CFSTR("Meon's Tools: Prevent display sleep & screen lock"),
        &_assertDisplayID
      );
      self.hasAssertDisplay = (ret == kIOReturnSuccess);
    }
    if (!self.hasAssertSystemIdle) {
      IOReturn ret = IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleSystemSleep,
        kIOPMAssertionLevelOn,
        CFSTR("Meon's Tools: Prevent idle system sleep"),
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
        CFSTR("Meon's Tools: Prevent clamshell/system sleep"),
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

- (BOOL)ensureVirtualDisplayMatching:(NSDictionary *)primaryDisplay {
  if (self.virtualDisplay && self.virtualDisplayID != 0 && CGDisplayIsActive(self.virtualDisplayID)) {
    return YES;
  }
  if (!VirtualDisplayClassesAvailable()) {
    return NO;
  }

  NSUInteger width = [primaryDisplay[@"width"] unsignedIntegerValue];
  NSUInteger height = [primaryDisplay[@"height"] unsignedIntegerValue];
  NSUInteger pixelWidth = [primaryDisplay[@"pixelWidth"] unsignedIntegerValue];
  NSUInteger pixelHeight = [primaryDisplay[@"pixelHeight"] unsignedIntegerValue];
  CGFloat refreshRate = [primaryDisplay[@"refreshRate"] doubleValue];

  if (width == 0) width = 1920;
  if (height == 0) height = 1080;
  if (pixelWidth < width) pixelWidth = width;
  if (pixelHeight < height) pixelHeight = height;
  if (refreshRate <= 0.0) refreshRate = 60.0;

  BOOL isHiDPI = (pixelWidth > width) || (pixelHeight > height);
  NSUInteger logicalWidth = width;
  NSUInteger logicalHeight = height;
  NSUInteger maxPixelsWide = 0;
  NSUInteger maxPixelsHigh = 0;
  (void)maxPixelsWide;
  (void)maxPixelsHigh;
  if (isHiDPI) {
    logicalWidth = MIN((NSUInteger)3840, MAX((NSUInteger)320, logicalWidth)) & ~(NSUInteger)1;
    logicalHeight = MIN((NSUInteger)3840, MAX((NSUInteger)320, logicalHeight)) & ~(NSUInteger)1;
    if (logicalWidth == 0) logicalWidth = 1920;
    if (logicalHeight == 0) logicalHeight = 1080;
    maxPixelsWide = logicalWidth * 2;
    maxPixelsHigh = logicalHeight * 2;
  } else {
    logicalWidth = MIN((NSUInteger)7680, MAX((NSUInteger)320, logicalWidth));
    logicalHeight = MIN((NSUInteger)7680, MAX((NSUInteger)320, logicalHeight));
    maxPixelsWide = logicalWidth;
    maxPixelsHigh = logicalHeight;
  }

  Class descClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
  Class dispClass = NSClassFromString(@"CGVirtualDisplay");
  Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
  Class settClass = NSClassFromString(@"CGVirtualDisplaySettings");

  id<MeonVirtualDisplayProto> vd = nil;
  @try {
    id<MeonVirtualDisplayDescriptorProto> desc = (id<MeonVirtualDisplayDescriptorProto>)[[descClass alloc] init];
    if (!desc) return NO;
    desc.queue = self.vdQueue;
    desc.name = @"Meon Virtual Display";
    desc.maxPixelsWide = (unsigned int)maxPixelsWide;
    desc.maxPixelsHigh = (unsigned int)maxPixelsHigh;
    if ([desc respondsToSelector:@selector(setSizeInMillimeters:)]) {
      // Fixed physical millimeter size + fixed serialNum so WindowServer's
      // GenerateInternalUUIDForDisplay always reuses one deterministic CFUUID
      // instead of leaking a new ColorSync device record on every run.
      desc.sizeInMillimeters = CGSizeMake(597.0, 336.0);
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
      desc.vendorID = kMeonVirtualVendor;
    }
    if ([desc respondsToSelector:@selector(setProductID:)]) {
      desc.productID = kMeonVirtualProduct;
    }
    if ([desc respondsToSelector:@selector(setSerialNum:)]) {
      desc.serialNum = 0x4D424447u; // 'MBDG'
    }
    if ([desc respondsToSelector:@selector(setTerminationHandler:)]) {
      desc.terminationHandler = ^(__unused id d, __unused id info) {};
    }

    vd = [(id<MeonVirtualDisplayProto>)[dispClass alloc] initWithDescriptor:desc];
    if (!vd || vd.displayID == 0) {
      return NO;
    }

    id modeLogical = [(id<MeonVirtualDisplayModeProto>)[modeClass alloc] initWithWidth:(unsigned int)logicalWidth
                                                                                height:(unsigned int)logicalHeight
                                                                           refreshRate:(double)refreshRate];
    if (!modeLogical) {
      return NO;
    }

    id<MeonVirtualDisplaySettingsProto> settings = (id<MeonVirtualDisplaySettingsProto>)[[settClass alloc] init];
    if (!settings) {
      return NO;
    }
    settings.modes = @[ modeLogical ];
    settings.hiDPI = isHiDPI ? YES : NO;

    if (![vd applySettings:settings]) {
      return NO;
    }
  } @catch (__unused NSException *exception) {
    [self releaseVirtualDisplay];
    return NO;
  }

  self.virtualDisplay = vd;
  self.virtualDisplayID = vd.displayID;

  for (int i = 0; i < 20; i++) {
    if (CGDisplayIsActive(self.virtualDisplayID)) {
      return YES;
    }
    usleep(50000);
  }
  if (CGDisplayIsActive(self.virtualDisplayID) != 0) {
    return YES;
  }
  [self releaseVirtualDisplay];
  return NO;
}

- (void)releaseVirtualDisplay {
  self.virtualDisplay = nil;
  self.virtualDisplayID = 0;
}

- (BOOL)hasOtherActiveDisplayBesides:(NSSet<NSNumber *> *)targetSet {
  for (NSNumber *num in OnlineDisplayIDs()) {
    if ([targetSet containsObject:num]) continue;
    CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
    if (CGDisplayIsActive(did)) {
      return YES;
    }
  }
  return NO;
}

- (BOOL)hasOtherActivePhysicalDisplayBesides:(NSSet<NSNumber *> *)targetSet {
  for (NSNumber *num in OnlineDisplayIDs()) {
    if ([targetSet containsObject:num]) continue;
    CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
    if (!CGDisplayIsActive(did)) continue;
    if (CGDisplayIsBuiltin(did)) return YES;
    if (IsPhysicalExternalDisplayID(did, self.virtualDisplayID)) return YES;
  }
  return NO;
}

- (void)removeBlackoutShields {
  for (NSWindow *win in self.shieldWindows) {
    [win orderOut:nil];
    [win close];
  }
  [self.shieldWindows removeAllObjects];
  [self.blankedDisplayIDs removeAllObjects];
}

- (void)applyBlackoutShieldToDisplays:(NSArray<NSNumber *> *)targetIDs {
  [self removeBlackoutShields];
  NSSet<NSNumber *> *targetSet = [NSSet setWithArray:targetIDs];

  for (NSScreen *screen in [NSScreen screens]) {
    NSNumber *screenID = screen.deviceDescription[@"NSScreenNumber"];
    if (![screenID isKindOfClass:[NSNumber class]] || ![targetSet containsObject:screenID]) {
      continue;
    }

    NSRect frame = screen.frame;
    MeonBlackoutPanel *win = [[MeonBlackoutPanel alloc]
      initWithContentRect:frame
                styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                  backing:NSBackingStoreBuffered
                    defer:NO];
    if (!win) continue;
    win.hidesOnDeactivate = NO;
    win.backgroundColor = [NSColor blackColor];
    win.opaque = YES;
    win.alphaValue = 1.0;
    win.hasShadow = NO;
    win.ignoresMouseEvents = YES;
    win.level = CGShieldingWindowLevel();
    win.sharingType = NSWindowSharingNone;
    win.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                             NSWindowCollectionBehaviorStationary |
                             NSWindowCollectionBehaviorFullScreenAuxiliary |
                             NSWindowCollectionBehaviorIgnoresCycle;
    win.releasedWhenClosed = NO;

    NSView *blackView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height)];
    blackView.wantsLayer = YES;
    blackView.layer.backgroundColor = [NSColor blackColor].CGColor;
    win.contentView = blackView;

    [win setFrame:frame display:YES];
    [win orderFrontRegardless];

    [self.shieldWindows addObject:win];
    [self.blankedDisplayIDs addObject:screenID];
  }
}

- (BOOL)setDisplayIDs:(NSArray<NSNumber *> *)displayIDs enabled:(BOOL)enabled option:(CGConfigureOption)option {
  CGSConfigureDisplayEnabledFn cfgFn = ResolveConfigureDisplayEnabled();
  if (!cfgFn || displayIDs.count == 0) return NO;

  CGDisplayConfigRef cfg = NULL;
  if (CGBeginDisplayConfiguration(&cfg) != kCGErrorSuccess || !cfg) {
    return NO;
  }
  for (NSNumber *num in displayIDs) {
    CGDirectDisplayID did = (CGDirectDisplayID)num.unsignedIntValue;
    CGError err = cfgFn(cfg, did, enabled);
    if (err != kCGErrorSuccess) {
      CGCancelDisplayConfiguration(cfg);
      return NO;
    }
  }
  CGError done = CGCompleteDisplayConfiguration(cfg, option);
  return done == kCGErrorSuccess;
}

- (void)emitStatusWithReason:(NSString *)reason {
  double now = MonotonicSeconds();
  self.lastStatusEmitTime = now;

  NSArray<NSDictionary *> *externals = ListPhysicalExternalDisplays(self.virtualDisplayID);
  double idleElapsed = MAX(0.0, now - self.lastMouseActivityTime);
  if ([self.state isEqualToString:@"blanked"]) {
    idleElapsed = self.thresholdSeconds;
  }

  BOOL anyShieldVisible = NO;
  for (NSWindow *win in self.shieldWindows) {
    if (win.isVisible && win.windowNumber > 0) {
      anyShieldVisible = YES;
      break;
    }
  }

  NSMutableDictionary *payload = [@{
    @"type": @"status",
    @"supported": @YES,
    @"softDisconnectSupported": @(ResolveConfigureDisplayEnabled() != NULL),
    @"virtualDisplaySupported": @(VirtualDisplayClassesAvailable()),
    @"clamshellClosed": @(IsClamshellClosed()),
    @"sleepDisabled": @(IsSystemSleepDisabled()),
    @"shieldVisible": @(anyShieldVisible),
    @"state": self.state ?: @"monitoring",
    @"configuredMode": self.configuredMode ?: @"blackout",
    @"effectiveMode": self.effectiveMode ?: @"",
    @"fallbackReason": self.fallbackReason ?: @"",
    @"lastError": self.lastError ?: @"",
    @"idleSeconds": @(llround(idleElapsed)),
    @"thresholdSeconds": @(llround(self.thresholdSeconds)),
    @"keepAwake": @(self.keepAwake),
    @"keepAwakeActive": @(self.hasAssertDisplay || self.hasAssertSystemIdle || self.hasAssertSystemSleep),
    @"virtualDisplayActive": @(self.virtualDisplayID != 0 && CGDisplayIsActive(self.virtualDisplayID) != 0),
    @"externalDisplays": externals,
  } mutableCopy];

  if (self.autoWakeDeadline > 0.0) {
    payload[@"autoWakeRemainingSeconds"] = @(MAX(0, (long long)ceil(self.autoWakeDeadline - now)));
  }
  if (reason.length > 0) {
    payload[@"event"] = reason;
  }
  EmitJSON(payload);
}

- (void)blankExternalDisplaysWithAutoWake:(double)autoWakeSeconds {
  if ([self.state isEqualToString:@"blanked"]) {
    [self emitStatusWithReason:@"already-blanked"];
    return;
  }

  NSArray<NSDictionary *> *externals = ListPhysicalExternalDisplays(self.virtualDisplayID);
  NSMutableArray<NSNumber *> *activeTargets = [NSMutableArray array];
  NSDictionary *primaryTarget = nil;
  for (NSDictionary *info in externals) {
    if ([info[@"active"] boolValue]) {
      [activeTargets addObject:info[@"id"]];
      if (!primaryTarget) primaryTarget = info;
    }
  }

  if (activeTargets.count == 0 || !primaryTarget) {
    self.lastError = @"";
    [self emitStatusWithReason:@"no-external-display"];
    return;
  }

  self.fallbackReason = @"";
  self.lastError = @"";
  NSSet<NSNumber *> *targetSet = [NSSet setWithArray:activeTargets];

  if ([self.configuredMode isEqualToString:@"soft-disconnect"]) {
    BOOL clamshellClosed = IsClamshellClosed();
    BOOL sleepDisabled = IsSystemSleepDisabled();
    BOOL hasOtherPhysical = [self hasOtherActivePhysicalDisplayBesides:targetSet];

    if (clamshellClosed && !sleepDisabled && !hasOtherPhysical) {
      // Never soft-disconnect the last active physical monitor in clamshell mode:
      // powerd ignores user-space IOPMAssertions and enters Clamshell Sleep after 10s DMGrace.
      self.fallbackReason = @"clamshell-guard";
    } else {
      CGSConfigureDisplayEnabledFn cfgFn = ResolveConfigureDisplayEnabled();
      if (!cfgFn) {
        self.fallbackReason = @"soft-disconnect-unavailable";
      } else {
        BOOL hasOther = [self hasOtherActiveDisplayBesides:targetSet];
        BOOL readyForDisconnect = hasOther || [self ensureVirtualDisplayMatching:primaryTarget];
        if (!readyForDisconnect) {
          self.fallbackReason = @"virtual-display-failed";
        } else {
          BOOL succeeded = NO;
          CGConfigureOption chosenOpt = kCGConfigureForAppOnly;
          CGConfigureOption attempts[2] = { kCGConfigureForAppOnly, kCGConfigureForSession };

          for (int a = 0; a < 2 && !succeeded; a++) {
            CGConfigureOption opt = attempts[a];
            if ([self setDisplayIDs:activeTargets enabled:NO option:opt]) {
              usleep(350000);
              BOOL allInactive = YES;
              for (NSNumber *num in activeTargets) {
                if (CGDisplayIsActive((CGDirectDisplayID)num.unsignedIntValue)) {
                  allInactive = NO;
                  break;
                }
              }
              if (allInactive) {
                succeeded = YES;
                chosenOpt = opt;
              }
            }
          }

          if (succeeded) {
            double now = MonotonicSeconds();
            [self.disabledDisplayIDs setArray:activeTargets];
            self.usedConfigureOption = chosenOpt;
            self.state = @"blanked";
            self.effectiveMode = @"soft-disconnect";
            self.blankGraceUntil = now + 1.5;
            self.autoWakeDeadline = (autoWakeSeconds > 0.0) ? (now + autoWakeSeconds) : 0.0;
            [self reanchorInputSample];
            [self emitStatusWithReason:@"blanked"];
            return;
          }

          [self setDisplayIDs:activeTargets enabled:YES option:kCGConfigureForSession];
          [self releaseVirtualDisplay];
          self.fallbackReason = @"soft-disconnect-unavailable";
        }
      }
    }
  }

  // Default or safe fallback: AppKit Pure-Black Shield Window
  [self applyBlackoutShieldToDisplays:activeTargets];
  if (self.shieldWindows.count == 0) {
    double now = MonotonicSeconds();
    self.lastError = @"无法创建安全黑幕窗口";
    self.lastMouseActivityTime = now - self.thresholdSeconds + 10.0;
    [self emitStatusWithReason:@"shield-failed"];
    return;
  }

  double now = MonotonicSeconds();
  self.state = @"blanked";
  self.effectiveMode = @"blackout";
  self.blankGraceUntil = now + 0.45;
  self.autoWakeDeadline = (autoWakeSeconds > 0.0) ? (now + autoWakeSeconds) : 0.0;
  [self reanchorInputSample];
  [self emitStatusWithReason:@"blanked"];
}

- (void)wakeExternalDisplaysWithReason:(NSString *)reason {
  self.sleepNowGeneration += 1;
  if ([self.effectiveMode isEqualToString:@"soft-disconnect"] || self.disabledDisplayIDs.count > 0) {
    NSArray<NSNumber *> *toRestore = [self.disabledDisplayIDs copy];
    if (toRestore.count > 0) {
      [self setDisplayIDs:toRestore enabled:YES option:self.usedConfigureOption];
      BOOL anyActive = NO;
      for (int i = 0; i < 30; i++) {
        for (NSNumber *num in toRestore) {
          if (CGDisplayIsActive((CGDirectDisplayID)num.unsignedIntValue)) {
            anyActive = YES;
            break;
          }
        }
        if (anyActive) break;
        if (i == 5) {
          CGConfigureOption retryOpt =
            (self.usedConfigureOption == kCGConfigureForAppOnly) ? kCGConfigureForSession : kCGConfigureForAppOnly;
          [self setDisplayIDs:toRestore enabled:YES option:retryOpt];
        }
        usleep(100000);
      }
    }
    [self.disabledDisplayIDs removeAllObjects];
  }
  [self releaseVirtualDisplay];

  [self removeBlackoutShields];

  self.state = @"monitoring";
  self.effectiveMode = @"";
  self.fallbackReason = @"";
  self.lastError = @"";
  self.autoWakeDeadline = 0.0;
  self.blankGraceUntil = 0.0;
  self.lastMouseActivityTime = MonotonicSeconds();
  [self reanchorInputSample];
  [self emitStatusWithReason:reason ?: @"woken"];
}

- (void)shutdownWithReason:(NSString *)reason {
  if (self.shuttingDown) return;
  self.shuttingDown = YES;
  self.sleepNowGeneration += 1;

  if (self.screenParamsObserver) {
    [[NSNotificationCenter defaultCenter] removeObserver:self.screenParamsObserver];
    self.screenParamsObserver = nil;
  }
  if (self.pollTimer) {
    dispatch_source_cancel(self.pollTimer);
    self.pollTimer = nil;
  }
  if (self.procSource) {
    dispatch_source_cancel(self.procSource);
    self.procSource = nil;
  }

  [self wakeExternalDisplaysWithReason:reason ?: @"shutdown"];
  self.keepAwake = NO;
  [self syncKeepAwakeAssertions];
  exit(0);
}

- (void)handleTick {
  if (self.shuttingDown) return;
  double now = MonotonicSeconds();

  if (self.blankGraceUntil > 0.0 && now < self.blankGraceUntil) {
    [self reanchorInputSample];
  } else {
    BOOL mouseMoved = NO;
    BOOL keyPressed = NO;
    [self detectInputActivityMouseMoved:&mouseMoved keyPressed:&keyPressed];

    if ([self.state isEqualToString:@"monitoring"]) {
      if (mouseMoved || keyPressed) {
        self.lastMouseActivityTime = now;
      } else if ((now - self.lastMouseActivityTime) >= self.thresholdSeconds) {
        NSArray<NSDictionary *> *externals = ListPhysicalExternalDisplays(self.virtualDisplayID);
        BOOL hasActiveExt = NO;
        for (NSDictionary *d in externals) {
          if ([d[@"active"] boolValue]) {
            hasActiveExt = YES;
            break;
          }
        }
        if (hasActiveExt) {
          [self blankExternalDisplaysWithAutoWake:0.0];
        } else {
          self.lastMouseActivityTime = now - self.thresholdSeconds + 5.0;
        }
      }
    } else if ([self.state isEqualToString:@"blanked"]) {
      if (self.autoWakeDeadline > 0.0 && now >= self.autoWakeDeadline) {
        [self wakeExternalDisplaysWithReason:@"auto-wake-timeout"];
      } else if (mouseMoved || keyPressed) {
        self.lastMouseActivityTime = now;
        [self wakeExternalDisplaysWithReason:mouseMoved ? @"mouse-moved" : @"key-pressed"];
      }
    }
  }

  if ((now - self.lastStatusEmitTime) >= 2.0) {
    [self emitStatusWithReason:nil];
  }
}

- (void)handleCommand:(NSDictionary *)cmdDict {
  if (self.shuttingDown || ![cmdDict isKindOfClass:[NSDictionary class]]) return;
  NSString *cmd = cmdDict[@"cmd"];
  if (![cmd isKindOfClass:[NSString class]]) return;

  if ([cmd isEqualToString:@"configure"]) {
    NSNumber *idleNum = cmdDict[@"idleSeconds"];
    NSString *modeStr = cmdDict[@"mode"];
    NSNumber *keepNum = cmdDict[@"keepAwake"];

    if ([idleNum isKindOfClass:[NSNumber class]]) {
      double nextThreshold = MAX(10.0, MIN(3600.0, idleNum.doubleValue));
      double now = MonotonicSeconds();
      if ((now - self.lastMouseActivityTime) >= nextThreshold) {
        self.lastMouseActivityTime = now;
      }
      self.thresholdSeconds = nextThreshold;
    }
    if ([modeStr isKindOfClass:[NSString class]]) {
      NSString *nextMode = [modeStr isEqualToString:@"soft-disconnect"] ? @"soft-disconnect" : @"blackout";
      if (![nextMode isEqualToString:self.configuredMode] && [self.state isEqualToString:@"blanked"]) {
        [self wakeExternalDisplaysWithReason:@"mode-changed"];
      }
      self.configuredMode = nextMode;
    }
    if ([keepNum isKindOfClass:[NSNumber class]]) {
      self.keepAwake = keepNum.boolValue;
      [self syncKeepAwakeAssertions];
    }
    [self emitStatusWithReason:@"configured"];
  } else if ([cmd isEqualToString:@"sleep-now"]) {
    NSNumber *autoWakeNum = cmdDict[@"autoWakeSeconds"];
    double rawAutoWake = [autoWakeNum isKindOfClass:[NSNumber class]] ? autoWakeNum.doubleValue : 15.0;
    double autoWake = MAX(5.0, MIN(60.0, rawAutoWake));
    self.sleepNowGeneration += 1;
    NSUInteger expectedGen = self.sleepNowGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(700 * NSEC_PER_MSEC)), self.queue, ^{
      __strong typeof(weakSelf) strongSelf = weakSelf;
      if (strongSelf && !strongSelf.shuttingDown && strongSelf.sleepNowGeneration == expectedGen) {
        [strongSelf blankExternalDisplaysWithAutoWake:autoWake];
      }
    });
  } else if ([cmd isEqualToString:@"wake-now"]) {
    self.sleepNowGeneration += 1;
    [self wakeExternalDisplaysWithReason:@"manual-wake"];
  } else if ([cmd isEqualToString:@"status"]) {
    [self emitStatusWithReason:@"status"];
  } else if ([cmd isEqualToString:@"quit"] || [cmd isEqualToString:@"stop"]) {
    self.sleepNowGeneration += 1;
    [self shutdownWithReason:cmd];
  }
}

- (void)start {
  // Defensive cleanup of any leftover ColorSync gamma tables from earlier versions
  CGDisplayRestoreColorSyncSettings();
  [self syncKeepAwakeAssertions];
  [self reanchorInputSample];

  __weak typeof(self) weakSelf = self;

  self.screenParamsObserver = [[NSNotificationCenter defaultCenter]
    addObserverForName:NSApplicationDidChangeScreenParametersNotification
                object:nil
                 queue:[NSOperationQueue mainQueue]
            usingBlock:^(__unused NSNotification *note) {
              __strong typeof(weakSelf) strongSelf = weakSelf;
              if (!strongSelf || strongSelf.shuttingDown) return;
              if ([strongSelf.state isEqualToString:@"blanked"] &&
                  [strongSelf.effectiveMode isEqualToString:@"blackout"] &&
                  strongSelf.blankedDisplayIDs.count > 0) {
                [strongSelf applyBlackoutShieldToDisplays:[strongSelf.blankedDisplayIDs copy]];
              }
            }];

  // Signal handlers
  int sigs[3] = { SIGINT, SIGTERM, SIGHUP };
  for (int i = 0; i < 3; i++) {
    signal(sigs[i], SIG_IGN);
    dispatch_source_t sigSrc = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, (uintptr_t)sigs[i], 0, self.queue);
    dispatch_source_set_event_handler(sigSrc, ^{
      [weakSelf shutdownWithReason:@"signal"];
    });
    dispatch_resume(sigSrc);
    [self.signalSources addObject:sigSrc];
  }

  // Parent process exit monitor so displays never remain blanked if parent Node sidecar dies
  if (self.parentPid > 1) {
    dispatch_source_t procSrc = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)self.parentPid, DISPATCH_PROC_EXIT, self.queue);
    if (procSrc) {
      dispatch_source_set_event_handler(procSrc, ^{
        [weakSelf shutdownWithReason:@"parent-exited"];
      });
      dispatch_resume(procSrc);
      self.procSource = procSrc;
    }
  }

  // 150ms idle & wake polling timer
  dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, self.queue);
  dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), 150 * NSEC_PER_MSEC, 30 * NSEC_PER_MSEC);
  dispatch_source_set_event_handler(timer, ^{
    [weakSelf handleTick];
  });
  dispatch_resume(timer);
  self.pollTimer = timer;

  // Background stdin command reader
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
      [weakSelf shutdownWithReason:@"stdin-eof"];
    });
  });

  [self emitStatusWithReason:@"started"];
}

@end

int main(int argc, const char *argv[]) {
  signal(SIGPIPE, SIG_IGN);
  @autoreleasepool {
    BOOL probeMode = NO;
    BOOL daemonMode = NO;
    pid_t parentPid = 0;
    double idleSeconds = 300.0;
    NSString *mode = @"blackout";
    BOOL keepAwake = YES;

    for (int i = 1; i < argc; i++) {
      if (strcmp(argv[i], "--probe") == 0) {
        probeMode = YES;
      } else if (strcmp(argv[i], "--daemon") == 0) {
        daemonMode = YES;
      } else if (strcmp(argv[i], "--parent-pid") == 0 && i + 1 < argc) {
        parentPid = (pid_t)atoi(argv[++i]);
      } else if (strcmp(argv[i], "--idle-seconds") == 0 && i + 1 < argc) {
        idleSeconds = atof(argv[++i]);
      } else if (strcmp(argv[i], "--mode") == 0 && i + 1 < argc) {
        mode = [NSString stringWithUTF8String:argv[++i]] ?: @"blackout";
      } else if (strcmp(argv[i], "--keep-awake") == 0 && i + 1 < argc) {
        keepAwake = atoi(argv[++i]) != 0;
      }
    }

    if (probeMode || !daemonMode) {
      NSArray<NSDictionary *> *externals = ListPhysicalExternalDisplays(0);
      EmitJSON(@{
        @"type": @"probe",
        @"supported": @YES,
        @"softDisconnectSupported": @(ResolveConfigureDisplayEnabled() != NULL),
        @"virtualDisplaySupported": @(VirtualDisplayClassesAvailable()),
        @"clamshellClosed": @(IsClamshellClosed()),
        @"sleepDisabled": @(IsSystemSleepDisabled()),
        @"externalDisplays": externals,
      });
      return 0;
    }

    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [NSApp finishLaunching];

    DisplayGuardController *controller = [[DisplayGuardController alloc] initWithParentPid:parentPid
                                                                               idleSeconds:idleSeconds
                                                                                      mode:mode
                                                                                 keepAwake:keepAwake];
    [controller start];
    [NSApp run];
  }
  return 0;
}
