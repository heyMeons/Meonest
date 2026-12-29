#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <IOKit/IOKitLib.h>
#import <dlfcn.h>
#import <errno.h>
#import <ifaddrs.h>
#import <libproc.h>
#import <mach/mach.h>
#import <mach/mach_host.h>
#import <mach/mach_time.h>
#import <math.h>
#import <net/if.h>
#import <signal.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <sys/attr.h>
#import <sys/mount.h>
#import <sys/param.h>
#import <sys/sysctl.h>
#import <unistd.h>

typedef struct {
  uint8_t major;
  uint8_t minor;
  uint8_t build;
  uint8_t reserved;
  uint16_t release;
} SMCKeyData_vers_t;

typedef struct {
  uint16_t version;
  uint16_t length;
  uint32_t cpuPLimit;
  uint32_t gpuPLimit;
  uint32_t memPLimit;
} SMCKeyData_pLimitData_t;

typedef struct {
  uint32_t dataSize;
  uint32_t dataType;
  uint8_t dataAttributes;
} SMCKeyData_keyInfo_t;

typedef struct {
  uint32_t key;
  SMCKeyData_vers_t vers;
  SMCKeyData_pLimitData_t pLimitData;
  SMCKeyData_keyInfo_t keyInfo;
  uint8_t result;
  uint8_t status;
  uint8_t data8;
  uint32_t data32;
  uint8_t bytes[32];
} SMCKeyData_t;

_Static_assert(sizeof(SMCKeyData_t) == 80, "SMCKeyData_t must be 80 bytes");

enum {
  kSMCReadKey = 5,
  kSMCGetKeyInfo = 9,
};

typedef void *(*IOHIDEventSystemClientCreateFn)(CFAllocatorRef allocator);
typedef void (*IOHIDEventSystemClientSetMatchingFn)(void *client, CFDictionaryRef match);
typedef CFArrayRef (*IOHIDEventSystemClientCopyServicesFn)(void *client);
typedef CFTypeRef (*IOHIDServiceClientCopyPropertyFn)(void *service, CFStringRef key);
typedef void *(*IOHIDServiceClientCopyEventFn)(void *service, int64_t type, int32_t options, int64_t timeout);
typedef double (*IOHIDEventGetFloatValueFn)(void *event, uint32_t field);

static double Round1(double v) {
  return round(v * 10.0) / 10.0;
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

static NSString *SafeTruncateWithEllipsis(NSString *str, NSUInteger maxLen) {
  if (!str || str.length <= maxLen) return str ?: @"";
  if (maxLen <= 3) return SafeTruncateString(str, maxLen);
  return [SafeTruncateString(str, maxLen - 3) stringByAppendingString:@"..."];
}

static uint32_t FourCC(const char *s) {
  return ((uint32_t)(uint8_t)s[0] << 24) |
         ((uint32_t)(uint8_t)s[1] << 16) |
         ((uint32_t)(uint8_t)s[2] << 8) |
         (uint32_t)(uint8_t)s[3];
}

static BOOL ReadSMCValue(io_connect_t conn, const char *keyStr, double *outVal) {
  if (conn == IO_OBJECT_NULL || !keyStr || strlen(keyStr) != 4 || !outVal) return NO;

  SMCKeyData_t inp;
  SMCKeyData_t out;
  memset(&inp, 0, sizeof(inp));
  memset(&out, 0, sizeof(out));

  inp.key = FourCC(keyStr);
  inp.data8 = kSMCGetKeyInfo;
  size_t outSize = sizeof(SMCKeyData_t);
  kern_return_t kr = IOConnectCallStructMethod(conn, 2, &inp, sizeof(SMCKeyData_t), &out, &outSize);
  if (kr != KERN_SUCCESS || out.result != 0 || out.keyInfo.dataSize == 0 || out.keyInfo.dataSize > 32) {
    return NO;
  }

  uint32_t ds = out.keyInfo.dataSize;
  uint32_t dt = out.keyInfo.dataType;

  memset(&inp, 0, sizeof(inp));
  memset(&out, 0, sizeof(out));
  inp.key = FourCC(keyStr);
  inp.keyInfo.dataSize = ds;
  inp.data8 = kSMCReadKey;
  outSize = sizeof(SMCKeyData_t);
  kr = IOConnectCallStructMethod(conn, 2, &inp, sizeof(SMCKeyData_t), &out, &outSize);
  if (kr != KERN_SUCCESS || out.result != 0) {
    return NO;
  }

  uint32_t typeFlt = FourCC("flt ");
  uint32_t typeFpe2 = FourCC("fpe2");
  uint32_t typeSp78 = FourCC("sp78");
  uint32_t typeUi8 = FourCC("ui8 ");

  if (dt == typeFlt && ds == 4) {
    float f = 0.0f;
    memcpy(&f, out.bytes, 4);
    if (!isfinite(f)) return NO;
    *outVal = (double)f;
    return YES;
  }
  if (dt == typeFpe2 && ds == 2) {
    uint16_t v = ((uint16_t)out.bytes[0] << 8) | (uint16_t)out.bytes[1];
    *outVal = (double)v / 4.0;
    return YES;
  }
  if (dt == typeSp78 && ds == 2) {
    int16_t v = (int16_t)(((uint16_t)out.bytes[0] << 8) | (uint16_t)out.bytes[1]);
    *outVal = (double)v / 256.0;
    return YES;
  }
  if (dt == typeUi8 && ds == 1) {
    *outVal = (double)out.bytes[0];
    return YES;
  }
  return NO;
}

static NSNumber *ReadIOHIDCpuTempFallback(void) {
  static dispatch_once_t onceToken;
  static IOHIDEventSystemClientCreateFn pCreate = NULL;
  static IOHIDEventSystemClientSetMatchingFn pSetMatching = NULL;
  static IOHIDEventSystemClientCopyServicesFn pCopyServices = NULL;
  static IOHIDServiceClientCopyPropertyFn pCopyProp = NULL;
  static IOHIDServiceClientCopyEventFn pCopyEvent = NULL;
  static IOHIDEventGetFloatValueFn pGetFloat = NULL;

  dispatch_once(&onceToken, ^{
    void *h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!h) return;
    pCreate = (IOHIDEventSystemClientCreateFn)dlsym(h, "IOHIDEventSystemClientCreate");
    pSetMatching = (IOHIDEventSystemClientSetMatchingFn)dlsym(h, "IOHIDEventSystemClientSetMatching");
    pCopyServices = (IOHIDEventSystemClientCopyServicesFn)dlsym(h, "IOHIDEventSystemClientCopyServices");
    pCopyProp = (IOHIDServiceClientCopyPropertyFn)dlsym(h, "IOHIDServiceClientCopyProperty");
    pCopyEvent = (IOHIDServiceClientCopyEventFn)dlsym(h, "IOHIDServiceClientCopyEvent");
    pGetFloat = (IOHIDEventGetFloatValueFn)dlsym(h, "IOHIDEventGetFloatValue");
  });

  if (!pCreate || !pSetMatching || !pCopyServices || !pCopyProp || !pCopyEvent || !pGetFloat) {
    return nil;
  }

  void *client = pCreate(kCFAllocatorDefault);
  if (!client) return nil;

  NSDictionary *match = @{@"PrimaryUsagePage": @(0xff00), @"PrimaryUsage": @(5)};
  pSetMatching(client, (__bridge CFDictionaryRef)match);
  CFArrayRef svcsRef = pCopyServices(client);
  if (!svcsRef) {
    CFRelease(client);
    return nil;
  }

  NSArray *svcs = CFBridgingRelease(svcsRef);
  double sum = 0.0;
  int count = 0;
  for (id svcObj in svcs) {
    void *svc = (__bridge void *)svcObj;
    CFTypeRef prop = pCopyProp(svc, CFSTR("Product"));
    NSString *name = prop ? CFBridgingRelease(prop) : nil;
    if (![name isKindOfClass:[NSString class]] || ![name hasPrefix:@"PMU tdie"]) {
      continue;
    }
    void *evt = pCopyEvent(svc, 15, 0, 0);
    if (!evt) continue;
    double t = pGetFloat(evt, (uint32_t)(15 << 16));
    CFRelease(evt);
    if (isfinite(t) && t > 5.0 && t < 130.0) {
      sum += t;
      count += 1;
    }
  }

  CFRelease(client);
  if (count == 0) return nil;
  return @(Round1(sum / (double)count));
}

static NSString *FormatBytesCompact(uint64_t bytes) {
  double gb = (double)bytes / 1073741824.0;
  if (gb >= 100.0) return [NSString stringWithFormat:@"%.0f GB", gb];
  if (gb >= 1.0) return [NSString stringWithFormat:@"%.1f GB", gb];
  double mb = (double)bytes / 1048576.0;
  return [NSString stringWithFormat:@"%.0f MB", mb];
}

static NSString *FormatBytesShortG(uint64_t bytes) {
  double gb = (double)bytes / 1073741824.0;
  return [NSString stringWithFormat:@"%.1fG", gb];
}

static NSString *ReadSysctlString(const char *name) {
  size_t len = 0;
  if (sysctlbyname(name, NULL, &len, NULL, 0) != 0 || len == 0 || len > 512) {
    return @"";
  }
  char *buf = (char *)calloc(len + 1, 1);
  if (!buf) return @"";
  NSString *out = @"";
  if (sysctlbyname(name, buf, &len, NULL, 0) == 0) {
    out = [NSString stringWithUTF8String:buf] ?: @"";
  }
  free(buf);
  return [out stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL ReadClamshellClosed(void) {
  io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
  if (root == IO_OBJECT_NULL) return NO;
  CFTypeRef prop = IORegistryEntryCreateCFProperty(root, CFSTR("AppleClamshellState"), kCFAllocatorDefault, 0);
  IOObjectRelease(root);
  if (!prop) return NO;
  id val = CFBridgingRelease(prop);
  if ([val isKindOfClass:[NSNumber class]]) {
    return [(NSNumber *)val boolValue];
  }
  return NO;
}

static uint64_t ReadSystemUptimeSeconds(void) {
  struct timeval boottime;
  memset(&boottime, 0, sizeof(boottime));
  size_t size = sizeof(boottime);
  int mib[2] = { CTL_KERN, KERN_BOOTTIME };
  if (sysctl(mib, 2, &boottime, &size, NULL, 0) == 0 && boottime.tv_sec > 0) {
    time_t now = time(NULL);
    if (now > boottime.tv_sec) {
      return (uint64_t)(now - boottime.tv_sec);
    }
  }
  return (uint64_t)llround([[NSProcessInfo processInfo] systemUptime]);
}

static void ReadNetworkInterfaceBytes(uint64_t *outRxBytes, uint64_t *outTxBytes) {
  uint64_t rx = 0;
  uint64_t tx = 0;
  struct ifaddrs *ifap = NULL;
  if (getifaddrs(&ifap) == 0 && ifap != NULL) {
    for (struct ifaddrs *ifa = ifap; ifa != NULL; ifa = ifa->ifa_next) {
      if (!ifa->ifa_name || !ifa->ifa_addr || !ifa->ifa_data) continue;
      if (ifa->ifa_addr->sa_family != AF_LINK) continue;
      if ((ifa->ifa_flags & IFF_UP) == 0 || (ifa->ifa_flags & IFF_LOOPBACK) != 0) continue;
      // Count physical en* interfaces (Wi-Fi / Ethernet / Thunderbolt) to avoid double-counting VPN utun tunnels
      if (strncmp(ifa->ifa_name, "en", 2) != 0) continue;
      struct if_data *ifd = (struct if_data *)ifa->ifa_data;
      rx += (uint64_t)ifd->ifi_ibytes;
      tx += (uint64_t)ifd->ifi_obytes;
    }
    freeifaddrs(ifap);
  }
  if (outRxBytes) *outRxBytes = rx;
  if (outTxBytes) *outTxBytes = tx;
}

static NSString *ExtractGroupNameFromPath(const char *pathBuf, pid_t pid) {
  if (pathBuf && pathBuf[0] != '\0') {
    NSString *full = [NSString stringWithUTF8String:pathBuf];
    if (full.length > 0) {
      NSRange helperRange = [full rangeOfString:@".app/Contents/Helpers/" options:NSCaseInsensitiveSearch];
      if (helperRange.location != NSNotFound) {
        NSString *helperName = [full lastPathComponent];
        if (helperName.length > 0) return helperName;
      }
      NSRange appRange = [full rangeOfString:@".app/" options:NSCaseInsensitiveSearch];
      if (appRange.location != NSNotFound) {
        NSString *appPrefix = [full substringToIndex:appRange.location];
        NSString *appBase = [appPrefix lastPathComponent];
        if (appBase.length > 0) return appBase;
      }
      NSString *last = [full lastPathComponent];
      if (last.length > 0) return last;
    }
  }
  char nameBuf[MAXCOMLEN + 1];
  memset(nameBuf, 0, sizeof(nameBuf));
  if (proc_name(pid, nameBuf, sizeof(nameBuf)) > 0 && nameBuf[0] != '\0') {
    return [NSString stringWithUTF8String:nameBuf] ?: [NSString stringWithFormat:@"pid-%d", (int)pid];
  }
  return [NSString stringWithFormat:@"pid-%d", (int)pid];
}

static BOOL IsProtectedBinaryPath(const char *pathBuf) {
  if (!pathBuf || pathBuf[0] == '\0') return NO;
  NSString *full = [[NSString stringWithUTF8String:pathBuf] lowercaseString];
  if (!full || full.length == 0) return NO;
  if ([full containsString:@"/meonbar.app/"] ||
      [full containsString:@"/meonest.app/"] ||
      [full hasSuffix:@"/meonbar"] ||
      [full hasSuffix:@"/meonest"] ||
      [full containsString:@"/tungsten edge.app/"] ||
      [full containsString:@"/tungstenedge.app/"] ||
      [full hasSuffix:@"/tungsten edge"] ||
      [full containsString:@"钨极"] ||
      [full containsString:@"鎢極"]) {
    return YES;
  }
  return NO;
}

static BOOL IsProtectedSystemGroup(NSString *name) {
  if (!name || name.length == 0) return YES;
  NSString *normalized = [[name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
  if (normalized.length == 0) return YES;
  static NSSet<NSString *> *protectedSet = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    protectedSet = [NSSet setWithArray:@[
      @"kernel_task",
      @"launchd",
      @"windowserver",
      @"loginwindow",
      @"coreaudiod",
      @"mds",
      @"mds_stores",
      @"logd",
      @"powerd",
      @"configd",
      @"opendirectoryd",
      @"trustd",
      @"tccd",
      @"usereventagent",
      @"controlcenter",
      @"dock",
      @"finder",
      @"meonest",
      @"meonbar",
      @"tungsten edge",
      @"tungstenedge",
      @"钨极",
      @"鎢極",
      @"sys-monitor",
      @"display-guard",
      @"virtual-display",
    ]];
  });
  if ([protectedSet containsObject:normalized]) return YES;
  if ([normalized containsString:@"tungsten edge"] ||
      [normalized containsString:@"钨极"] ||
      [normalized containsString:@"鎢極"]) {
    return YES;
  }
  return NO;
}

static BOOL IsVerifiedKillablePid(pid_t pid, uid_t myUid, pid_t myPid, pid_t parentPid, NSString *expectedName) {
  if (pid <= 1 || pid == myPid || (parentPid > 0 && pid == parentPid)) return NO;
  if (!expectedName || expectedName.length == 0 || IsProtectedSystemGroup(expectedName)) return NO;
  struct proc_bsdinfo bsdInfo;
  memset(&bsdInfo, 0, sizeof(bsdInfo));
  int rc = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, (int)sizeof(bsdInfo));
  if (rc <= 0 || bsdInfo.pbi_uid != myUid) return NO;
  char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
  memset(pathBuf, 0, sizeof(pathBuf));
  proc_pidpath(pid, pathBuf, sizeof(pathBuf));
  if (IsProtectedBinaryPath(pathBuf)) return NO;
  NSString *liveName = ExtractGroupNameFromPath(pathBuf, pid);
  if (IsProtectedSystemGroup(liveName)) return NO;
  return [liveName isEqualToString:expectedName];
}

static int ReadKernArgmax(void) {
  static int cachedArgmax = 0;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    int mib[2] = { CTL_KERN, KERN_ARGMAX };
    int argmax = 0;
    size_t size = sizeof(argmax);
    if (sysctl(mib, 2, &argmax, &size, NULL, 0) == 0 && argmax > 0) {
      if (argmax > 2 * 1024 * 1024) {
        argmax = 2 * 1024 * 1024;
      } else if (argmax < 65536) {
        argmax = 65536;
      }
      cachedArgmax = argmax;
    } else {
      cachedArgmax = 1048576;
    }
  });
  return cachedArgmax;
}

static NSDictionary<NSNumber *, NSNumber *> *ReadPerPidGpuTimesNs(void) {
  NSMutableDictionary<NSNumber *, NSNumber *> *result = [NSMutableDictionary dictionary];
  io_iterator_t accelIter = IO_OBJECT_NULL;
  kern_return_t kr = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &accelIter);
  if (kr != KERN_SUCCESS || accelIter == IO_OBJECT_NULL) {
    return result;
  }

  io_registry_entry_t accel = IO_OBJECT_NULL;
  while ((accel = IOIteratorNext(accelIter)) != IO_OBJECT_NULL) {
    io_iterator_t childIter = IO_OBJECT_NULL;
    if (IORegistryEntryGetChildIterator(accel, kIOServicePlane, &childIter) == KERN_SUCCESS && childIter != IO_OBJECT_NULL) {
      io_registry_entry_t child = IO_OBJECT_NULL;
      while ((child = IOIteratorNext(childIter)) != IO_OBJECT_NULL) {
        CFMutableDictionaryRef propsRef = NULL;
        if (IORegistryEntryCreateCFProperties(child, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS && propsRef) {
          NSDictionary *props = CFBridgingRelease(propsRef);
          NSString *creator = [props[@"IOUserClientCreator"] isKindOfClass:[NSString class]] ? props[@"IOUserClientCreator"] : nil;
          NSArray *appUsage = [props[@"AppUsage"] isKindOfClass:[NSArray class]] ? props[@"AppUsage"] : nil;
          if (creator && appUsage.count > 0) {
            pid_t pid = 0;
            const char *cStr = [creator UTF8String];
            if (cStr && sscanf(cStr, "pid %d,", &pid) == 1 && pid > 0) {
              uint64_t sumGpuNs = 0;
              for (id item in appUsage) {
                if (![item isKindOfClass:[NSDictionary class]]) continue;
                id acc = ((NSDictionary *)item)[@"accumulatedGPUTime"];
                if ([acc isKindOfClass:[NSNumber class]]) {
                  sumGpuNs += [acc unsignedLongLongValue];
                }
              }
              if (sumGpuNs > 0) {
                NSNumber *pidKey = @(pid);
                uint64_t prevSum = [result[pidKey] unsignedLongLongValue];
                result[pidKey] = @(prevSum + sumGpuNs);
              }
            }
          }
        }
        IOObjectRelease(child);
      }
      IOObjectRelease(childIter);
    }
    IOObjectRelease(accel);
  }
  IOObjectRelease(accelIter);
  return result;
}

static void ReadSystemGpuStats(double *outDevicePct, double *outRendererPct, uint64_t *outInUseMemBytes) {
  double devicePct = 0.0;
  double rendererPct = 0.0;
  uint64_t memBytes = 0;

  io_iterator_t accelIter = IO_OBJECT_NULL;
  if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &accelIter) == KERN_SUCCESS) {
    io_service_t accel = IO_OBJECT_NULL;
    while ((accel = IOIteratorNext(accelIter)) != IO_OBJECT_NULL) {
      CFMutableDictionaryRef propsRef = NULL;
      if (IORegistryEntryCreateCFProperties(accel, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS && propsRef) {
        NSDictionary *props = CFBridgingRelease(propsRef);
        NSDictionary *perf = [props[@"PerformanceStatistics"] isKindOfClass:[NSDictionary class]]
          ? props[@"PerformanceStatistics"]
          : nil;
        if (perf) {
          id dev = perf[@"Device Utilization %"];
          if ([dev isKindOfClass:[NSNumber class]]) {
            double v = [dev doubleValue];
            if (isfinite(v) && v > devicePct) devicePct = MIN(100.0, MAX(0.0, v));
          }
          id ren = perf[@"Renderer Utilization %"];
          if ([ren isKindOfClass:[NSNumber class]]) {
            double v = [ren doubleValue];
            if (isfinite(v) && v > rendererPct) rendererPct = MIN(100.0, MAX(0.0, v));
          }
          id mem = perf[@"In use system memory"];
          if ([mem isKindOfClass:[NSNumber class]]) {
            uint64_t m = [mem unsignedLongLongValue];
            if (m > memBytes) memBytes = m;
          }
        }
      }
      IOObjectRelease(accel);
    }
    IOObjectRelease(accelIter);
  }

  if (outDevicePct) *outDevicePct = Round1(devicePct);
  if (outRendererPct) *outRendererPct = Round1(rendererPct);
  if (outInUseMemBytes) *outInUseMemBytes = memBytes;
}

static NSString *FormatSessionProcLabel(NSString *command, NSString *fallbackName) {
  NSString *raw = [command isKindOfClass:[NSString class]]
    ? [command stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
    : @"";
  NSString *fallback = ([fallbackName isKindOfClass:[NSString class]] && fallbackName.length > 0) ? fallbackName : @"进程";
  if (raw.length == 0) return fallback;

  NSArray<NSString *> *rawParts = [raw componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSMutableArray<NSString *> *tokens = [NSMutableArray array];
  for (NSString *t in rawParts) {
    if (t.length > 0) [tokens addObject:t];
  }
  if (tokens.count == 0) return fallback;

  NSString *port = @"";
  NSCharacterSet *digitsOnly = [NSCharacterSet decimalDigitCharacterSet];
  for (NSUInteger i = 0; i < tokens.count; i++) {
    NSString *tok = tokens[i];
    if ([tok isEqualToString:@"--port"] || [tok isEqualToString:@"-p"]) {
      if (i + 1 < tokens.count) {
        NSString *nxt = tokens[i + 1];
        if (nxt.length >= 2 && nxt.length <= 5 && [nxt stringByTrimmingCharactersInSet:digitsOnly].length == 0) {
          port = nxt;
          break;
        }
      }
    } else if ([tok hasPrefix:@"--port="]) {
      NSString *val = [tok substringFromIndex:[@"--port=" length]];
      if (val.length >= 2 && val.length <= 5 && [val stringByTrimmingCharactersInSet:digitsOnly].length == 0) {
        port = val;
        break;
      }
    }
  }
  NSString *portSuffix = port.length > 0 ? [NSString stringWithFormat:@" (:%@)", port] : @"";

  static NSSet<NSString *> *runtimes = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    runtimes = [NSSet setWithArray:@[@"node", @"bun", @"deno", @"python", @"python3", @"ruby", @"tsx", @"ts-node"]];
  });

  NSString *firstBase = [[tokens[0] lastPathComponent] lowercaseString];
  NSString *label = @"";

  if ([runtimes containsObject:firstBase] && tokens.count > 1) {
    NSString *second = tokens[1];
    NSRange binRange = [second rangeOfString:@"/node_modules/.bin/"];
    if (binRange.location != NSNotFound) {
      NSString *tool = [second lastPathComponent];
      NSString *projectRoot = [second substringToIndex:binRange.location];
      NSString *projectName = [projectRoot lastPathComponent];
      label = projectName.length > 0 ? [NSString stringWithFormat:@"%@ · %@", tool, projectName] : tool;
    } else if ([second isEqualToString:@"-c"] || [second isEqualToString:@"-e"]) {
      NSString *rest = tokens.count > 2 ? [[tokens subarrayWithRange:NSMakeRange(2, tokens.count - 2)] componentsJoinedByString:@" "] : @"";
      if (rest.length > 28) rest = SafeTruncateString(rest, 28);
      label = rest.length > 0
        ? [NSString stringWithFormat:@"%@ %@ %@", [tokens[0] lastPathComponent], second, rest]
        : [NSString stringWithFormat:@"%@ %@", [tokens[0] lastPathComponent], second];
    } else if (![second hasPrefix:@"-"]) {
      label = [NSString stringWithFormat:@"%@ %@", [tokens[0] lastPathComponent], [second lastPathComponent]];
    }
  }

  if (label.length == 0) {
    NSString *cmdBase = [tokens[0] lastPathComponent];
    if (cmdBase.length == 0) cmdBase = fallback;
    NSMutableArray<NSString *> *subParts = [NSMutableArray array];
    for (NSUInteger i = 1; i < tokens.count && subParts.count < 2; i++) {
      NSString *t = tokens[i];
      if ([t isEqualToString:@"--port"] || [t isEqualToString:@"-p"] || (port.length > 0 && [t isEqualToString:port]) || [t hasPrefix:@"--port="]) {
        continue;
      }
      if ([t hasPrefix:@"--"] && subParts.count > 0) continue;
      [subParts addObject:[t containsString:@"/"] ? [t lastPathComponent] : t];
    }
    label = subParts.count > 0 ? [NSString stringWithFormat:@"%@ %@", cmdBase, [subParts componentsJoinedByString:@" "]] : cmdBase;
  }

  NSString *full = [NSString stringWithFormat:@"%@%@", label, portSuffix];
  if (full.length > 56) {
    full = SafeTruncateWithEllipsis(full, 56);
  }
  return full;
}

static BOOL ReadProcArgsAndConvId(pid_t pid,
                                  int argmax,
                                  NSMutableData *reusableBuffer,
                                  NSString **outCommand,
                                  NSString **outConvId) {
  if (pid <= 1 || argmax <= 0) return NO;
  size_t cap = (size_t)MIN(argmax, 2 * 1024 * 1024);
  NSMutableData *bufData = reusableBuffer;
  if (!bufData) {
    bufData = [NSMutableData dataWithLength:cap];
  } else if (bufData.length < cap) {
    [bufData setLength:cap];
  }
  char *buf = (char *)bufData.mutableBytes;
  if (!buf) return NO;

  int mib[3] = { CTL_KERN, KERN_PROCARGS2, pid };
  size_t len = cap;
  if (sysctl(mib, 3, buf, &len, NULL, 0) != 0 || len < sizeof(int)) {
    return NO;
  }

  int argc = 0;
  memcpy(&argc, buf, sizeof(int));
  if (argc < 0 || argc > 4096) {
    return NO;
  }

  size_t pos = sizeof(int);
  while (pos < len && buf[pos] != '\0') pos++;
  while (pos < len && buf[pos] == '\0') pos++;

  NSMutableArray<NSString *> *argvList = [NSMutableArray array];
  for (int i = 0; i < argc && pos < len; i++) {
    size_t start = pos;
    while (pos < len && buf[pos] != '\0') pos++;
    if (pos > start) {
      NSString *arg = [[NSString alloc] initWithBytes:(buf + start) length:(pos - start) encoding:NSUTF8StringEncoding];
      if (!arg) {
        arg = [[NSString alloc] initWithBytes:(buf + start) length:(pos - start) encoding:NSISOLatin1StringEncoding];
      }
      if (arg) [argvList addObject:arg];
    }
    if (pos < len) pos++;
  }

  NSString *convId = nil;
  static const char prefix[] = "ANTIGRAVITY_CONVERSATION_ID=";
  size_t prefixLen = sizeof(prefix) - 1;
  while (pos < len) {
    while (pos < len && buf[pos] == '\0') pos++;
    if (pos >= len) break;
    size_t start = pos;
    while (pos < len && buf[pos] != '\0') pos++;
    size_t itemLen = pos - start;
    if (itemLen > prefixLen && memcmp(buf + start, prefix, prefixLen) == 0) {
      convId = [[NSString alloc] initWithBytes:(buf + start + prefixLen)
                                        length:(itemLen - prefixLen)
                                      encoding:NSUTF8StringEncoding];
      break;
    }
  }

  if (outCommand) {
    if (argvList.count > 0) {
      NSString *joined = [argvList componentsJoinedByString:@" "];
      if (joined.length > 260) {
        joined = SafeTruncateWithEllipsis(joined, 260);
      }
      *outCommand = joined;
    } else {
      *outCommand = @"";
    }
  }
  if (outConvId) {
    *outConvId = convId;
  }
  return YES;
}

static BOOL IsWrapperSessionCommand(NSString *grpName, NSString *command) {
  static NSSet<NSString *> *wrappers = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    wrappers = [NSSet setWithArray:@[
      @"sh", @"zsh", @"bash", @"dash", @"fish",
      @"npm", @"npx", @"pnpm", @"yarn", @"corepack",
      @"env", @"time", @"nohup", @"script", @"timeout"
    ]];
  });
  NSString *lowGrp = [[grpName ?: @"" lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([wrappers containsObject:lowGrp]) return YES;
  NSString *trimmed = [command ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (trimmed.length == 0) return NO;
  NSRange spRange = [trimmed rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]];
  NSString *firstTok = spRange.location == NSNotFound ? trimmed : [trimmed substringToIndex:spRange.location];
  NSString *firstBase = [[firstTok lastPathComponent] lowercaseString];
  if ([wrappers containsObject:firstBase]) return YES;
  if ([trimmed containsString:@"/npm-cli.js"]) return YES;
  return NO;
}

static BOOL IsVerifiedKillableSessionPid(pid_t pid,
                                         uid_t myUid,
                                         pid_t myPid,
                                         pid_t parentPid,
                                         NSString *expectedConvId,
                                         int argmax,
                                         NSMutableData *reusableBuffer) {
  if (pid <= 1 || pid == myPid || (parentPid > 0 && pid == parentPid)) return NO;
  if (!expectedConvId || expectedConvId.length == 0) return NO;
  struct proc_bsdinfo bsdInfo;
  memset(&bsdInfo, 0, sizeof(bsdInfo));
  int rc = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, (int)sizeof(bsdInfo));
  if (rc <= 0 || bsdInfo.pbi_uid != myUid) return NO;
  char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
  memset(pathBuf, 0, sizeof(pathBuf));
  proc_pidpath(pid, pathBuf, sizeof(pathBuf));
  if (IsProtectedBinaryPath(pathBuf)) return NO;
  NSString *grpName = ExtractGroupNameFromPath(pathBuf, pid);
  if (IsProtectedSystemGroup(grpName)) return NO;
  NSString *liveConvId = nil;
  if (!ReadProcArgsAndConvId(pid, argmax, reusableBuffer, nil, &liveConvId)) return NO;
  return liveConvId.length > 0 && [liveConvId isEqualToString:expectedConvId];
}

@interface SysMonitorCollector : NSObject
@property (nonatomic) BOOL probeMode;
@property (nonatomic) BOOL hasPrevCpu;
@property (nonatomic) BOOL hasLastValidCpuPct;
@property (nonatomic) double lastTotalCpuPct;
@property (nonatomic) double lastUserCpuPct;
@property (nonatomic) double lastSysCpuPct;
@property (nonatomic) uint64_t prevUserTicks;
@property (nonatomic) uint64_t prevSysTicks;
@property (nonatomic) uint64_t prevNiceTicks;
@property (nonatomic) uint64_t prevIdleTicks;
@property (nonatomic) uint64_t prevSampleMachTime;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *prevProcCpuTimes;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *prevProcGpuTimes;
@property (nonatomic, strong) NSMutableData *procArgsBuffer;
@property (nonatomic) mach_timebase_info_data_t timebase;
@property (nonatomic, copy) NSString *cachedChipName;
@property (nonatomic) int cachedCpuCores;
@property (nonatomic) int cachedPerfCores;
@property (nonatomic) int cachedEffCores;
@property (nonatomic) uint64_t cachedMemTotalBytes;
@property (nonatomic) BOOL hasPrevNet;
@property (nonatomic) uint64_t prevNetRxBytes;
@property (nonatomic) uint64_t prevNetTxBytes;
@property (nonatomic) uint64_t prevNetMachTime;
@property (nonatomic, strong) NSISO8601DateFormatter *isoFormatter;
@property (nonatomic) pid_t ignoredParentPid;
- (NSDictionary *)collectSnapshot;
@end

@implementation SysMonitorCollector

- (instancetype)init {
  self = [super init];
  if (self) {
    mach_timebase_info(&_timebase);
    if (_timebase.denom == 0) {
      _timebase.numer = 1;
      _timebase.denom = 1;
    }
    _prevProcCpuTimes = [NSMutableDictionary dictionary];
    _prevProcGpuTimes = [NSMutableDictionary dictionary];
    _procArgsBuffer = [NSMutableData dataWithLength:(NSUInteger)ReadKernArgmax()];
    _isoFormatter = [[NSISO8601DateFormatter alloc] init];

    NSString *brand = ReadSysctlString("machdep.cpu.brand_string");
    if (brand.length == 0) {
      brand = ReadSysctlString("hw.model");
    }
    _cachedChipName = brand ?: @"Apple Silicon";

    int ncpu = 0;
    size_t ncpuLen = sizeof(ncpu);
    if (sysctlbyname("hw.ncpu", &ncpu, &ncpuLen, NULL, 0) == 0 && ncpu > 0) {
      _cachedCpuCores = ncpu;
    }
    int pCores = 0;
    size_t pLen = sizeof(pCores);
    if (sysctlbyname("hw.perflevel0.logicalcpu", &pCores, &pLen, NULL, 0) == 0 && pCores > 0) {
      _cachedPerfCores = pCores;
    }
    int eCores = 0;
    size_t eLen = sizeof(eCores);
    if (sysctlbyname("hw.perflevel1.logicalcpu", &eCores, &eLen, NULL, 0) == 0 && eCores > 0) {
      _cachedEffCores = eCores;
    }

    uint64_t memTotal = 0;
    size_t memLen = sizeof(memTotal);
    if (sysctlbyname("hw.memsize", &memTotal, &memLen, NULL, 0) == 0) {
      _cachedMemTotalBytes = memTotal;
    }
  }
  return self;
}

- (NSDictionary *)collectSnapshot {
  // 1. CPU usage ticks
  double totalCpuPct = 0.0;
  double userCpuPct = 0.0;
  double sysCpuPct = 0.0;

  host_cpu_load_info_data_t cpuInfo;
  mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
  if (host_statistics64(mach_host_self(), HOST_CPU_LOAD_INFO, (host_info64_t)&cpuInfo, &count) == KERN_SUCCESS) {
    uint64_t u = cpuInfo.cpu_ticks[CPU_STATE_USER];
    uint64_t s = cpuInfo.cpu_ticks[CPU_STATE_SYSTEM];
    uint64_t n = cpuInfo.cpu_ticks[CPU_STATE_NICE];
    uint64_t i = cpuInfo.cpu_ticks[CPU_STATE_IDLE];

    if (_hasPrevCpu) {
      uint64_t du = u >= _prevUserTicks ? (u - _prevUserTicks) : 0;
      uint64_t ds = s >= _prevSysTicks ? (s - _prevSysTicks) : 0;
      uint64_t dn = n >= _prevNiceTicks ? (n - _prevNiceTicks) : 0;
      uint64_t di = i >= _prevIdleTicks ? (i - _prevIdleTicks) : 0;
      uint64_t totalDelta = du + ds + dn + di;

      if (totalDelta == 0 && _probeMode) {
        usleep(25000);
        mach_msg_type_number_t retryCount = HOST_CPU_LOAD_INFO_COUNT;
        if (host_statistics64(mach_host_self(), HOST_CPU_LOAD_INFO, (host_info64_t)&cpuInfo, &retryCount) == KERN_SUCCESS) {
          u = cpuInfo.cpu_ticks[CPU_STATE_USER];
          s = cpuInfo.cpu_ticks[CPU_STATE_SYSTEM];
          n = cpuInfo.cpu_ticks[CPU_STATE_NICE];
          i = cpuInfo.cpu_ticks[CPU_STATE_IDLE];
          du = u >= _prevUserTicks ? (u - _prevUserTicks) : 0;
          ds = s >= _prevSysTicks ? (s - _prevSysTicks) : 0;
          dn = n >= _prevNiceTicks ? (n - _prevNiceTicks) : 0;
          di = i >= _prevIdleTicks ? (i - _prevIdleTicks) : 0;
          totalDelta = du + ds + dn + di;
        }
      }

      if (totalDelta > 0) {
        userCpuPct = Round1(((double)(du + dn) / (double)totalDelta) * 100.0);
        sysCpuPct = Round1(((double)ds / (double)totalDelta) * 100.0);
        totalCpuPct = Round1(((double)(du + ds + dn) / (double)totalDelta) * 100.0);
        _lastUserCpuPct = userCpuPct;
        _lastSysCpuPct = sysCpuPct;
        _lastTotalCpuPct = totalCpuPct;
        _hasLastValidCpuPct = YES;
      } else if (!_probeMode && _hasLastValidCpuPct) {
        userCpuPct = _lastUserCpuPct;
        sysCpuPct = _lastSysCpuPct;
        totalCpuPct = _lastTotalCpuPct;
      }
    }
    _prevUserTicks = u;
    _prevSysTicks = s;
    _prevNiceTicks = n;
    _prevIdleTicks = i;
    _hasPrevCpu = YES;
  }

  double loads[3] = {0.0, 0.0, 0.0};
  getloadavg(loads, 3);
  NSArray *loadAvgArr = @[@(round(loads[0] * 100.0) / 100.0), @(round(loads[1] * 100.0) / 100.0), @(round(loads[2] * 100.0) / 100.0)];

  // 2. SMC Sensors (CPU/GPU/Battery temp, Fans, Power)
  NSNumber *cpuTempNum = nil;
  NSNumber *cpuMaxTempNum = nil;
  NSNumber *gpuTempNum = nil;
  NSNumber *smcBattTempNum = nil;
  NSNumber *systemPowerW = nil;
  NSNumber *adapterPowerW = nil;
  NSMutableArray *fansArr = [NSMutableArray array];

  io_service_t smcSvc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
  if (smcSvc != IO_OBJECT_NULL) {
    io_connect_t smcConn = IO_OBJECT_NULL;
    if (IOServiceOpen(smcSvc, mach_task_self(), 0, &smcConn) == KERN_SUCCESS && smcConn != IO_OBJECT_NULL) {
      const char *cpuKeys[] = {
        "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0T", "Tp0b", "Tp0f", "Tp0j", "Tp0n",
        "Te05", "Te0L", "Te0P", "Te0S", "TC0P", "TC0D"
      };
      double cpuSum = 0.0;
      double cpuMax = 0.0;
      int cpuHits = 0;
      for (size_t idx = 0; idx < sizeof(cpuKeys) / sizeof(cpuKeys[0]); idx++) {
        double v = 0.0;
        if (ReadSMCValue(smcConn, cpuKeys[idx], &v) && v > 5.0 && v < 130.0) {
          cpuSum += v;
          if (v > cpuMax) cpuMax = v;
          cpuHits += 1;
        }
      }
      if (cpuHits > 0) {
        cpuTempNum = @(Round1(cpuSum / (double)cpuHits));
        cpuMaxTempNum = @(Round1(cpuMax));
      }

      const char *gpuKeys[] = {"Tg05", "Tg0D", "Tg0L", "Tg0T", "Tg0f", "Tg0j", "TG0P"};
      double gpuSum = 0.0;
      int gpuHits = 0;
      for (size_t idx = 0; idx < sizeof(gpuKeys) / sizeof(gpuKeys[0]); idx++) {
        double v = 0.0;
        if (ReadSMCValue(smcConn, gpuKeys[idx], &v) && v > 5.0 && v < 130.0) {
          gpuSum += v;
          gpuHits += 1;
        }
      }
      if (gpuHits > 0) {
        gpuTempNum = @(Round1(gpuSum / (double)gpuHits));
      }

      double battT = 0.0;
      if (ReadSMCValue(smcConn, "TB0T", &battT) && battT > 0.0 && battT < 90.0) {
        smcBattTempNum = @(Round1(battT));
      }

      double pstr = 0.0;
      if (ReadSMCValue(smcConn, "PSTR", &pstr) && pstr > 0.0 && pstr < 300.0) {
        systemPowerW = @(Round1(pstr));
      }
      double pdtr = 0.0;
      if (ReadSMCValue(smcConn, "PDTR", &pdtr) && pdtr > 0.0 && pdtr < 300.0) {
        adapterPowerW = @(Round1(pdtr));
      }

      double fnumVal = 0.0;
      if (ReadSMCValue(smcConn, "FNum", &fnumVal) && fnumVal >= 1.0) {
        int fanCount = (int)fnumVal;
        if (fanCount > 4) fanCount = 4;
        for (int f = 0; f < fanCount; f++) {
          char kAc[5], kMn[5], kMx[5];
          snprintf(kAc, sizeof(kAc), "F%dAc", f);
          snprintf(kMn, sizeof(kMn), "F%dMn", f);
          snprintf(kMx, sizeof(kMx), "F%dMx", f);
          double rpm = 0.0, mn = 0.0, mx = 0.0;
          if (ReadSMCValue(smcConn, kAc, &rpm)) {
            ReadSMCValue(smcConn, kMn, &mn);
            ReadSMCValue(smcConn, kMx, &mx);
            [fansArr addObject:@{
              @"index": @(f),
              @"rpm": @((int)llround(rpm)),
              @"minRpm": @((int)llround(mn)),
              @"maxRpm": @((int)llround(mx)),
            }];
          }
        }
      }
      IOServiceClose(smcConn);
    }
    IOObjectRelease(smcSvc);
  }

  if (!cpuTempNum) {
    cpuTempNum = ReadIOHIDCpuTempFallback();
    if (cpuTempNum) cpuMaxTempNum = cpuTempNum;
  }

  // 3. Memory & Pressure
  uint64_t totalMemBytes = _cachedMemTotalBytes;
  uint64_t appBytes = 0;
  uint64_t wiredBytes = 0;
  uint64_t compressedBytes = 0;
  uint64_t cachedBytes = 0;
  uint64_t usedMemBytes = 0;
  uint64_t freeMemBytes = 0;

  vm_size_t pageSize = vm_kernel_page_size;
  if (pageSize == 0) pageSize = 16384;
  vm_statistics64_data_t vmStats;
  mach_msg_type_number_t vmCount = HOST_VM_INFO64_COUNT;
  if (host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&vmStats, &vmCount) == KERN_SUCCESS) {
    uint64_t internal = (uint64_t)vmStats.internal_page_count;
    uint64_t purgeable = (uint64_t)vmStats.purgeable_count;
    uint64_t appPages = internal > purgeable ? (internal - purgeable) : 0;
    appBytes = appPages * (uint64_t)pageSize;
    wiredBytes = (uint64_t)vmStats.wire_count * (uint64_t)pageSize;
    compressedBytes = (uint64_t)vmStats.compressor_page_count * (uint64_t)pageSize;
    cachedBytes = ((uint64_t)vmStats.external_page_count + purgeable) * (uint64_t)pageSize;
    usedMemBytes = appBytes + wiredBytes + compressedBytes;
    if (totalMemBytes > 0 && usedMemBytes > totalMemBytes) {
      usedMemBytes = totalMemBytes;
    }
    freeMemBytes = totalMemBytes > usedMemBytes ? (totalMemBytes - usedMemBytes) : 0;
  }

  struct xsw_usage swapUsage;
  memset(&swapUsage, 0, sizeof(swapUsage));
  size_t swapLen = sizeof(swapUsage);
  sysctlbyname("vm.swapusage", &swapUsage, &swapLen, NULL, 0);

  int pressureRaw = 1;
  size_t presLen = sizeof(pressureRaw);
  sysctlbyname("kern.memorystatus_vm_pressure_level", &pressureRaw, &presLen, NULL, 0);
  NSString *pressureStr = @"normal";
  if (pressureRaw == 2) pressureStr = @"warn";
  else if (pressureRaw >= 4) pressureStr = @"critical";

  // 4. Disk (/System/Volumes/Data fallback /, preferring APFS AvailableCapacityForImportantUsage)
  uint64_t diskTotal = 0;
  uint64_t diskFree = 0;
  uint64_t diskStrictFree = 0;
  uint64_t diskPurgeable = 0;
  uint64_t diskSystemBytes = 0;
  uint64_t diskUsed = 0;
  double diskUsedPct = 0.0;
  BOOL hasSeparateDataVolume = [[NSFileManager defaultManager] fileExistsAtPath:@"/System/Volumes/Data"];
  NSURL *diskURL = hasSeparateDataVolume
    ? [NSURL fileURLWithPath:@"/System/Volumes/Data" isDirectory:YES]
    : [NSURL fileURLWithPath:@"/" isDirectory:YES];
  NSDictionary<NSURLResourceKey, id> *volVals = [diskURL resourceValuesForKeys:@[
    NSURLVolumeTotalCapacityKey,
    NSURLVolumeAvailableCapacityForImportantUsageKey,
    NSURLVolumeAvailableCapacityKey,
  ] error:nil];
  if ([volVals[NSURLVolumeTotalCapacityKey] isKindOfClass:[NSNumber class]]) {
    long long totalLL = [volVals[NSURLVolumeTotalCapacityKey] longLongValue];
    if (totalLL > 0) diskTotal = (uint64_t)totalLL;
  }
  NSNumber *importantAvail = volVals[NSURLVolumeAvailableCapacityForImportantUsageKey];
  NSNumber *stdAvail = volVals[NSURLVolumeAvailableCapacityKey];
  if ([stdAvail isKindOfClass:[NSNumber class]] && [stdAvail longLongValue] >= 0) {
    diskStrictFree = (uint64_t)[stdAvail longLongValue];
  }
  if ([importantAvail isKindOfClass:[NSNumber class]] && [importantAvail longLongValue] > 0) {
    diskFree = (uint64_t)[importantAvail longLongValue];
    if (diskStrictFree > 0 && diskFree > diskStrictFree) {
      diskPurgeable = diskFree - diskStrictFree;
    } else if (diskStrictFree == 0) {
      diskStrictFree = diskFree;
    }
  } else {
    diskFree = diskStrictFree;
  }
  if (hasSeparateDataVolume) {
    const char *sysMounts[] = {
      "/",
      "/System/Volumes/Preboot",
      "/System/Volumes/Update",
      "/System/Volumes/Recovery",
    };
    uint64_t sysSum = 0;
    for (size_t mi = 0; mi < sizeof(sysMounts) / sizeof(sysMounts[0]); mi++) {
      struct attrlist al;
      memset(&al, 0, sizeof(al));
      al.bitmapcount = ATTR_BIT_MAP_COUNT;
      al.volattr = ATTR_VOL_INFO | ATTR_VOL_SPACEUSED;
      struct {
        uint32_t length;
        off_t spaceUsed;
      } __attribute__((aligned(4), packed)) vbuf;
      memset(&vbuf, 0, sizeof(vbuf));
      if (getattrlist(sysMounts[mi], &al, &vbuf, sizeof(vbuf), 0) == 0 && vbuf.spaceUsed > 0) {
        sysSum += (uint64_t)vbuf.spaceUsed;
      }
    }
    if (sysSum > 0 && (diskTotal == 0 || sysSum < diskTotal)) {
      diskSystemBytes = sysSum;
    }
  }
  if (diskTotal == 0) {
    struct statfs sfs;
    if (statfs("/System/Volumes/Data", &sfs) == 0 || statfs("/", &sfs) == 0) {
      diskTotal = (uint64_t)sfs.f_blocks * (uint64_t)sfs.f_bsize;
      diskFree = (uint64_t)sfs.f_bavail * (uint64_t)sfs.f_bsize;
      diskStrictFree = diskFree;
    }
  }
  if (diskTotal > 0) {
    if (diskFree > diskTotal) diskFree = diskTotal;
    if (diskStrictFree > diskTotal) diskStrictFree = diskTotal;
    diskUsed = diskTotal - diskFree;
    diskUsedPct = Round1(((double)diskUsed / (double)diskTotal) * 100.0);
  }

  // 5. Battery & Clamshell
  BOOL battPresent = NO;
  int battPct = 0;
  BOOL extConnected = NO;
  BOOL isCharging = NO;
  BOOL fullyCharged = NO;
  int cycleCount = 0;
  int healthPct = 0;
  NSNumber *battTempNum = smcBattTempNum;
  NSNumber *adapterWattsNum = nil;
  BOOL thermallyLimited = NO;
  NSString *chargeState = @"battery";

  io_service_t battSvc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"));
  if (battSvc != IO_OBJECT_NULL) {
    CFMutableDictionaryRef battPropsRef = NULL;
    if (IORegistryEntryCreateCFProperties(battSvc, &battPropsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS && battPropsRef) {
      NSDictionary *bp = CFBridgingRelease(battPropsRef);
      battPresent = [bp[@"BatteryInstalled"] boolValue];
      battPct = [bp[@"CurrentCapacity"] intValue];
      extConnected = [bp[@"ExternalConnected"] boolValue];
      isCharging = [bp[@"IsCharging"] boolValue];
      fullyCharged = [bp[@"FullyCharged"] boolValue];
      cycleCount = [bp[@"CycleCount"] intValue];

      double nomCap = [bp[@"NominalChargeCapacity"] doubleValue];
      double desCap = [bp[@"DesignCapacity"] doubleValue];
      if (nomCap > 0.0 && desCap > 0.0) {
        int hp = (int)llround((nomCap * 100.0) / desCap);
        if (hp < 0) hp = 0;
        if (hp > 100) hp = 100;
        healthPct = hp;
      }
      if (!battTempNum && [bp[@"Temperature"] isKindOfClass:[NSNumber class]]) {
        double rawT = [bp[@"Temperature"] doubleValue];
        double tempC = -1.0;
        if (rawT > 2500.0 && rawT < 4000.0) {
          tempC = (rawT / 10.0) - 273.15;
        } else if (rawT > 0.0 && rawT <= 2500.0) {
          tempC = rawT / 100.0;
        }
        if (isfinite(tempC) && tempC > 0.0 && tempC < 95.0) {
          battTempNum = @(Round1(tempC));
        }
      }
      NSDictionary *ad = bp[@"AdapterDetails"];
      if ([ad isKindOfClass:[NSDictionary class]] && ad[@"Watts"]) {
        adapterWattsNum = @([ad[@"Watts"] intValue]);
      }
      NSDictionary *cd = bp[@"ChargerData"];
      uint64_t notChargingReason = 0;
      if ([cd isKindOfClass:[NSDictionary class]]) {
        notChargingReason = [cd[@"NotChargingReason"] unsignedLongLongValue];
        thermallyLimited = [cd[@"TimeChargingThermallyLimited"] unsignedLongLongValue] > 0;
      }

      if (isCharging) {
        chargeState = @"charging";
      } else if (fullyCharged || (extConnected && battPct >= 99)) {
        chargeState = @"full";
      } else if (extConnected && (((notChargingReason & 0x01000000ULL) != 0) || (battPct >= 78 && battPct <= 82))) {
        chargeState = @"obc-hold";
      } else if (extConnected) {
        chargeState = @"plugged-idle";
      } else {
        chargeState = @"battery";
      }
    }
    IOObjectRelease(battSvc);
  }

  BOOL clamshellClosed = ReadClamshellClosed();

  // 6. Top Processes grouped by App name (zero forks)
  uint64_t nowMach = mach_absolute_time();
  uint64_t elapsedNs = 0;
  if (_prevSampleMachTime > 0 && nowMach > _prevSampleMachTime) {
    uint64_t deltaMach = nowMach - _prevSampleMachTime;
    elapsedNs = (deltaMach * (uint64_t)_timebase.numer) / (uint64_t)_timebase.denom;
  }
  _prevSampleMachTime = nowMach;

  NSMutableDictionary<NSNumber *, NSNumber *> *nextProcCpuTimes = [NSMutableDictionary dictionary];
  NSMutableDictionary<NSNumber *, NSNumber *> *nextProcGpuTimes = [NSMutableDictionary dictionary];
  NSDictionary<NSNumber *, NSNumber *> *currGpuTimes = ReadPerPidGpuTimesNs();
  NSMutableDictionary<NSString *, NSMutableDictionary *> *groups = [NSMutableDictionary dictionary];
  NSMutableDictionary<NSNumber *, NSDictionary *> *convRawProcs = [NSMutableDictionary dictionary];
  int argmax = ReadKernArgmax();

  uid_t myUid = getuid();
  pid_t myPid = getpid();
  int pidCountEst = proc_listallpids(NULL, 0);
  if (pidCountEst > 0) {
    int cap = pidCountEst + 128;
    pid_t *pids = (pid_t *)calloc((size_t)cap, sizeof(pid_t));
    if (pids) {
      int nPids = proc_listallpids(pids, cap * (int)sizeof(pid_t));
      if (nPids > cap) nPids = cap;
      for (int idx = 0; idx < nPids; idx++) {
        pid_t pid = pids[idx];
        if (pid <= 0) continue;

        struct rusage_info_v4 ri;
        memset(&ri, 0, sizeof(ri));
        if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&ri) != 0) {
          continue;
        }

        uint64_t curCpuMach = ri.ri_user_time + ri.ri_system_time;
        NSNumber *pidKey = @(pid);
        nextProcCpuTimes[pidKey] = @(curCpuMach);

        double cpuPct = 0.0;
        if (elapsedNs > 1000000ULL) {
          NSNumber *prevCpuNum = _prevProcCpuTimes[pidKey];
          if (prevCpuNum) {
            uint64_t prevCpuMach = [prevCpuNum unsignedLongLongValue];
            if (curCpuMach >= prevCpuMach) {
              uint64_t dCpuMach = curCpuMach - prevCpuMach;
              uint64_t dCpuNs = (dCpuMach * (uint64_t)_timebase.numer) / (uint64_t)_timebase.denom;
              cpuPct = ((double)dCpuNs / (double)elapsedNs) * 100.0;
              if (!isfinite(cpuPct) || cpuPct < 0.0) cpuPct = 0.0;
            }
          }
        }

        double gpuPct = 0.0;
        NSNumber *curGpuNum = currGpuTimes[pidKey];
        if (curGpuNum) {
          uint64_t curGpuNs = [curGpuNum unsignedLongLongValue];
          nextProcGpuTimes[pidKey] = @(curGpuNs);
          if (elapsedNs > 1000000ULL) {
            NSNumber *prevGpuNum = _prevProcGpuTimes[pidKey];
            if (prevGpuNum) {
              uint64_t prevGpuNs = [prevGpuNum unsignedLongLongValue];
              if (curGpuNs >= prevGpuNs) {
                uint64_t dGpuNs = curGpuNs - prevGpuNs;
                gpuPct = ((double)dGpuNs / (double)elapsedNs) * 100.0;
                if (!isfinite(gpuPct) || gpuPct < 0.0) gpuPct = 0.0;
                if (gpuPct > 100.0) gpuPct = 100.0;
              }
            }
          }
        }

        char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
        memset(pathBuf, 0, sizeof(pathBuf));
        proc_pidpath(pid, pathBuf, sizeof(pathBuf));
        NSString *grpName = ExtractGroupNameFromPath(pathBuf, pid);
        if (grpName.length == 0) continue;

        NSMutableDictionary *entry = groups[grpName];
        if (!entry) {
          entry = [@{
            @"name": grpName,
            @"procs": @(0),
            @"cpuPercent": @(0.0),
            @"gpuPercent": @(0.0),
            @"memBytes": @((unsigned long long)0),
            @"userPids": [NSMutableArray array],
          } mutableCopy];
          groups[grpName] = entry;
        }
        entry[@"procs"] = @([entry[@"procs"] intValue] + 1);
        entry[@"cpuPercent"] = @([entry[@"cpuPercent"] doubleValue] + cpuPct);
        entry[@"gpuPercent"] = @(MIN(100.0, [entry[@"gpuPercent"] doubleValue] + gpuPct));
        entry[@"memBytes"] = @([entry[@"memBytes"] unsignedLongLongValue] + (unsigned long long)ri.ri_phys_footprint);

        if (pid > 1 && pid != myPid && (_ignoredParentPid <= 0 || pid != _ignoredParentPid) &&
            !IsProtectedSystemGroup(grpName) && !IsProtectedBinaryPath(pathBuf)) {
          struct proc_bsdinfo bsdInfo;
          memset(&bsdInfo, 0, sizeof(bsdInfo));
          if (proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, (int)sizeof(bsdInfo)) > 0 && bsdInfo.pbi_uid == myUid) {
            NSMutableArray *uPids = entry[@"userPids"];
            if (uPids.count < 64) {
              [uPids addObject:@(pid)];
            }
            NSString *cmd = nil;
            NSString *convId = nil;
            if (ReadProcArgsAndConvId(pid, argmax, _procArgsBuffer, &cmd, &convId) && convId.length > 0) {
              convRawProcs[pidKey] = @{
                @"pid": pidKey,
                @"ppid": @(bsdInfo.pbi_ppid),
                @"conversationId": convId,
                @"name": grpName,
                @"command": cmd ?: grpName,
                @"cpuPercent": @(cpuPct),
                @"gpuPercent": @(gpuPct),
                @"memBytes": @((unsigned long long)ri.ri_phys_footprint),
                @"isWrapper": @(IsWrapperSessionCommand(grpName, cmd ?: @"")),
              };
            }
          }
        }
      }
      free(pids);
    }
  }
  _prevProcCpuTimes = nextProcCpuTimes;
  _prevProcGpuTimes = nextProcGpuTimes;

  // Collapse parent-child wrappers sharing the same ANTIGRAVITY_CONVERSATION_ID
  NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *sessionTrees = [NSMutableDictionary dictionary];
  for (NSNumber *pidKey in convRawProcs) {
    NSDictionary *node = convRawProcs[pidKey];
    NSString *convId = node[@"conversationId"];
    pid_t rootPid = (pid_t)[pidKey intValue];
    NSInteger depth = 0;
    NSNumber *curKey = pidKey;
    for (int hop = 0; hop < 32; hop++) {
      NSDictionary *curNode = convRawProcs[curKey];
      if (!curNode) break;
      NSNumber *ppidKey = curNode[@"ppid"];
      NSDictionary *parentNode = ppidKey ? convRawProcs[ppidKey] : nil;
      if (!parentNode || ![parentNode[@"conversationId"] isEqualToString:convId]) break;
      rootPid = (pid_t)[ppidKey intValue];
      curKey = ppidKey;
      depth++;
    }
    NSString *treeKey = [NSString stringWithFormat:@"%@::%d", convId, (int)rootPid];
    NSMutableArray *list = sessionTrees[treeKey];
    if (!list) {
      list = [NSMutableArray array];
      sessionTrees[treeKey] = list;
    }
    NSMutableDictionary *withDepth = [node mutableCopy];
    withDepth[@"depth"] = @(depth);
    withDepth[@"rootPid"] = @(rootPid);
    [list addObject:withDepth];
  }

  NSMutableArray *sessionProcs = [NSMutableArray arrayWithCapacity:sessionTrees.count];
  for (NSString *treeKey in sessionTrees) {
    NSArray<NSDictionary *> *nodes = sessionTrees[treeKey];
    if (nodes.count == 0) continue;

    double sumCpu = 0.0;
    double sumGpu = 0.0;
    unsigned long long sumMem = 0;
    NSMutableArray<NSNumber *> *treePids = [NSMutableArray arrayWithCapacity:nodes.count];
    NSDictionary *bestRep = nodes[0];
    BOOL bestHasNonWrapper = NO;

    for (NSDictionary *n in nodes) {
      sumCpu += [n[@"cpuPercent"] doubleValue];
      sumGpu += [n[@"gpuPercent"] doubleValue];
      sumMem += [n[@"memBytes"] unsignedLongLongValue];
      [treePids addObject:n[@"pid"]];

      BOOL isWrap = [n[@"isWrapper"] boolValue];
      if (!bestHasNonWrapper && !isWrap) {
        bestRep = n;
        bestHasNonWrapper = YES;
        continue;
      }
      if (bestHasNonWrapper && isWrap) {
        continue;
      }
      NSInteger nDepth = [n[@"depth"] integerValue];
      NSInteger bDepth = [bestRep[@"depth"] integerValue];
      if (!isWrap) {
        if (nDepth < bDepth) {
          bestRep = n;
        } else if (nDepth == bDepth) {
          double nScore = [n[@"cpuPercent"] doubleValue] + [n[@"gpuPercent"] doubleValue];
          double bScore = [bestRep[@"cpuPercent"] doubleValue] + [bestRep[@"gpuPercent"] doubleValue];
          if (nScore > bScore || (nScore == bScore && [n[@"memBytes"] unsignedLongLongValue] > [bestRep[@"memBytes"] unsignedLongLongValue])) {
            bestRep = n;
          }
        }
      } else {
        if (nDepth > bDepth || (nDepth == bDepth && [n[@"memBytes"] unsignedLongLongValue] > [bestRep[@"memBytes"] unsignedLongLongValue])) {
          bestRep = n;
        }
      }
    }

    if (sumGpu > 100.0) sumGpu = 100.0;
    [sessionProcs addObject:@{
      @"conversationId": bestRep[@"conversationId"],
      @"rootPid": bestRep[@"rootPid"],
      @"pid": bestRep[@"pid"],
      @"pids": [treePids copy],
      @"procs": @(nodes.count),
      @"name": bestRep[@"name"],
      @"command": bestRep[@"command"],
      @"cpuPercent": @(Round1(sumCpu)),
      @"gpuPercent": @(Round1(sumGpu)),
      @"memBytes": @(sumMem),
      @"canKill": @YES,
    }];
  }

  [sessionProcs sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
    double sa = [a[@"cpuPercent"] doubleValue] + [a[@"gpuPercent"] doubleValue];
    double sb = [b[@"cpuPercent"] doubleValue] + [b[@"gpuPercent"] doubleValue];
    if (sa > sb) return NSOrderedAscending;
    if (sa < sb) return NSOrderedDescending;
    unsigned long long ma = [a[@"memBytes"] unsignedLongLongValue];
    unsigned long long mb = [b[@"memBytes"] unsignedLongLongValue];
    if (ma > mb) return NSOrderedAscending;
    if (ma < mb) return NSOrderedDescending;
    int pa = [a[@"rootPid"] intValue];
    int pb = [b[@"rootPid"] intValue];
    if (pa < pb) return NSOrderedAscending;
    if (pa > pb) return NSOrderedDescending;
    return NSOrderedSame;
  }];

  NSArray *allGroups = [groups allValues];
  NSArray *sortedCpu = [allGroups sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
    double ca = [a[@"cpuPercent"] doubleValue];
    double cb = [b[@"cpuPercent"] doubleValue];
    if (ca > cb) return NSOrderedAscending;
    if (ca < cb) return NSOrderedDescending;
    double ga = [a[@"gpuPercent"] doubleValue];
    double gb = [b[@"gpuPercent"] doubleValue];
    if (ga > gb) return NSOrderedAscending;
    if (ga < gb) return NSOrderedDescending;
    unsigned long long ma = [a[@"memBytes"] unsignedLongLongValue];
    unsigned long long mb = [b[@"memBytes"] unsignedLongLongValue];
    if (ma > mb) return NSOrderedAscending;
    if (ma < mb) return NSOrderedDescending;
    return NSOrderedSame;
  }];
  NSArray *sortedMem = [allGroups sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
    unsigned long long ma = [a[@"memBytes"] unsignedLongLongValue];
    unsigned long long mb = [b[@"memBytes"] unsignedLongLongValue];
    if (ma > mb) return NSOrderedAscending;
    if (ma < mb) return NSOrderedDescending;
    double ca = [a[@"cpuPercent"] doubleValue];
    double cb = [b[@"cpuPercent"] doubleValue];
    if (ca > cb) return NSOrderedAscending;
    if (ca < cb) return NSOrderedDescending;
    return NSOrderedSame;
  }];

  NSMutableArray *topCpu = [NSMutableArray arrayWithCapacity:5];
  for (NSUInteger i = 0; i < sortedCpu.count && i < 5; i++) {
    NSDictionary *g = sortedCpu[i];
    NSArray *uPids = g[@"userPids"];
    BOOL canKill = (uPids.count > 0) && !IsProtectedSystemGroup(g[@"name"]);
    [topCpu addObject:@{
      @"name": g[@"name"],
      @"procs": g[@"procs"],
      @"cpuPercent": @(Round1([g[@"cpuPercent"] doubleValue])),
      @"gpuPercent": @(Round1([g[@"gpuPercent"] doubleValue])),
      @"memBytes": g[@"memBytes"],
      @"pids": uPids ? [uPids copy] : @[],
      @"canKill": @(canKill),
    }];
  }

  NSMutableArray *topMem = [NSMutableArray arrayWithCapacity:5];
  for (NSUInteger i = 0; i < sortedMem.count && i < 5; i++) {
    NSDictionary *g = sortedMem[i];
    NSArray *uPids = g[@"userPids"];
    BOOL canKill = (uPids.count > 0) && !IsProtectedSystemGroup(g[@"name"]);
    [topMem addObject:@{
      @"name": g[@"name"],
      @"procs": g[@"procs"],
      @"cpuPercent": @(Round1([g[@"cpuPercent"] doubleValue])),
      @"gpuPercent": @(Round1([g[@"gpuPercent"] doubleValue])),
      @"memBytes": g[@"memBytes"],
      @"pids": uPids ? [uPids copy] : @[],
      @"canKill": @(canKill),
    }];
  }

  double sysGpuPct = 0.0;
  double sysGpuRendererPct = 0.0;
  uint64_t sysGpuMemBytes = 0;
  ReadSystemGpuStats(&sysGpuPct, &sysGpuRendererPct, &sysGpuMemBytes);

  uint64_t uptimeSec = ReadSystemUptimeSeconds();
  uint64_t netRxTotal = 0;
  uint64_t netTxTotal = 0;
  ReadNetworkInterfaceBytes(&netRxTotal, &netTxTotal);
  double netRxPerSec = 0.0;
  double netTxPerSec = 0.0;
  uint64_t netMach = mach_absolute_time();
  if (_hasPrevNet && _prevNetMachTime > 0 && netMach > _prevNetMachTime) {
    uint64_t dMach = netMach - _prevNetMachTime;
    uint64_t dNs = (dMach * (uint64_t)_timebase.numer) / (uint64_t)_timebase.denom;
    if (dNs > 5000000ULL) {
      double sec = (double)dNs / 1e9;
      if (netRxTotal >= _prevNetRxBytes) {
        netRxPerSec = Round1((double)(netRxTotal - _prevNetRxBytes) / sec);
      }
      if (netTxTotal >= _prevNetTxBytes) {
        netTxPerSec = Round1((double)(netTxTotal - _prevNetTxBytes) / sec);
      }
    }
  }
  _prevNetRxBytes = netRxTotal;
  _prevNetTxBytes = netTxTotal;
  _prevNetMachTime = netMach;
  _hasPrevNet = YES;

  return @{
    @"type": @"metrics",
    @"supported": @YES,
    @"updatedAt": [_isoFormatter stringFromDate:[NSDate date]] ?: @"",
    @"chipName": _cachedChipName,
    @"cpuCores": @(_cachedCpuCores),
    @"perfCores": @(_cachedPerfCores),
    @"effCores": @(_cachedEffCores),
    @"uptimeSeconds": @(uptimeSec),
    @"clamshellClosed": @(clamshellClosed),
    @"cpu": @{
      @"totalPercent": @(totalCpuPct),
      @"userPercent": @(userCpuPct),
      @"sysPercent": @(sysCpuPct),
      @"tempC": cpuTempNum ?: [NSNull null],
      @"maxTempC": cpuMaxTempNum ?: [NSNull null],
      @"gpuTempC": gpuTempNum ?: [NSNull null],
      @"loadAvg": loadAvgArr,
    },
    @"gpu": @{
      @"totalPercent": @(sysGpuPct),
      @"rendererPercent": @(sysGpuRendererPct),
      @"inUseMemBytes": @(sysGpuMemBytes),
      @"tempC": gpuTempNum ?: [NSNull null],
    },
    @"fans": fansArr,
    @"power": @{
      @"systemWatts": systemPowerW ?: [NSNull null],
      @"adapterWatts": adapterPowerW ?: [NSNull null],
    },
    @"memory": @{
      @"totalBytes": @(totalMemBytes),
      @"usedBytes": @(usedMemBytes),
      @"appBytes": @(appBytes),
      @"wiredBytes": @(wiredBytes),
      @"compressedBytes": @(compressedBytes),
      @"cachedBytes": @(cachedBytes),
      @"freeBytes": @(freeMemBytes),
      @"swapUsedBytes": @(swapUsage.xsu_used),
      @"swapTotalBytes": @(swapUsage.xsu_total),
      @"pressure": pressureStr,
    },
    @"disk": @{
      @"totalBytes": @(diskTotal),
      @"usedBytes": @(diskUsed),
      @"freeBytes": @(diskFree),
      @"strictFreeBytes": @(diskStrictFree),
      @"purgeableBytes": @(diskPurgeable),
      @"systemBytes": @(diskSystemBytes),
      @"usedPercent": @(diskUsedPct),
    },
    @"network": @{
      @"rxBytesPerSec": @(netRxPerSec),
      @"txBytesPerSec": @(netTxPerSec),
    },
    @"battery": @{
      @"present": @(battPresent),
      @"percent": @(battPct),
      @"externalConnected": @(extConnected),
      @"isCharging": @(isCharging),
      @"fullyCharged": @(fullyCharged),
      @"chargeState": chargeState,
      @"cycleCount": @(cycleCount),
      @"healthPercent": @(healthPct),
      @"tempC": battTempNum ?: [NSNull null],
      @"adapterWatts": adapterWattsNum ?: [NSNull null],
      @"thermallyLimited": @(thermallyLimited),
    },
    @"topCpu": topCpu,
    @"topMem": topMem,
    @"sessionProcs": sessionProcs,
  };
}

@end

static void EmitJsonLine(NSDictionary *dict) {
  @autoreleasepool {
    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:0 error:&err];
    if (!data || err) return;
    fwrite(data.bytes, 1, data.length, stdout);
    fwrite("\n", 1, 1, stdout);
    fflush(stdout);
  }
}

@interface SysMonitorDaemon : NSObject <NSMenuDelegate>
@property (nonatomic, strong) SysMonitorCollector *collector;
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSMenu *statusMenu;
@property (nonatomic, strong) NSDictionary *latestSnapshot;
@property (nonatomic, strong) NSTimer *sampleTimer;
@property (nonatomic, strong) NSTimer *watchdogTimer;
@property (nonatomic, strong) NSMutableArray<dispatch_source_t> *signalSources;
@property (nonatomic) pid_t parentPid;
@property (nonatomic) NSInteger intervalSeconds;
@property (nonatomic) BOOL showMenuBar;
@property (nonatomic, copy) NSString *menuBarMode;
@property (nonatomic) BOOL stopping;
@property (nonatomic, strong) NSDictionary<NSString *, NSDictionary *> *sessionMeta;
@property (nonatomic) BOOL restrictionsMetaReceived;
@property (nonatomic) NSInteger activeRestrictionsCount;
@property (nonatomic) NSInteger suiteActiveCount;
@property (nonatomic) BOOL hasRestrictionsSnapshot;
- (void)start;
- (void)stopAndExit;
@end

@implementation SysMonitorDaemon

- (instancetype)initWithParentPid:(pid_t)parentPid
                  intervalSeconds:(NSInteger)intervalSeconds
                      showMenuBar:(BOOL)showMenuBar
                      menuBarMode:(NSString *)menuBarMode {
  self = [super init];
  if (self) {
    _collector = [[SysMonitorCollector alloc] init];
    _collector.ignoredParentPid = parentPid;
    _parentPid = parentPid;
    _intervalSeconds = MAX(2, MIN(60, intervalSeconds));
    _showMenuBar = showMenuBar;
    _menuBarMode = [menuBarMode isEqualToString:@"full"] ? @"full" : @"compact";
  }
  return self;
}

- (void)ensureStatusItem {
  if (!_showMenuBar) {
    if (_statusItem) {
      [[NSStatusBar systemStatusBar] removeStatusItem:_statusItem];
      _statusItem = nil;
      _statusMenu = nil;
    }
    return;
  }
  if (!_statusItem) {
    _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    _statusMenu = [[NSMenu alloc] initWithTitle:@"Meon's Tools 系统监控"];
    _statusMenu.delegate = self;
    _statusItem.menu = _statusMenu;
    if (_statusItem.button) {
      _statusItem.button.font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium];
      _statusItem.button.title = @"监控...";
    }
  }
  [self updateStatusItemTitle];
}

- (void)updateStatusItemTitle {
  if (!_showMenuBar || !_statusItem || !_statusItem.button) return;
  NSDictionary *snap = _latestSnapshot;
  if (!snap) {
    _statusItem.button.title = @"监控...";
    return;
  }

  NSDictionary *cpu = snap[@"cpu"] ?: @{};
  NSDictionary *mem = snap[@"memory"] ?: @{};
  id tempObj = cpu[@"tempC"];
  BOOL hasTemp = [tempObj isKindOfClass:[NSNumber class]];
  double tempC = hasTemp ? [tempObj doubleValue] : 0.0;
  double cpuPct = [cpu[@"totalPercent"] doubleValue];
  uint64_t memUsed = [mem[@"usedBytes"] unsignedLongLongValue];
  NSString *pressure = [mem[@"pressure"] isKindOfClass:[NSString class]] ? mem[@"pressure"] : @"normal";

  NSString *memStr = FormatBytesShortG(memUsed);
  NSString *text = nil;
  if ([_menuBarMode isEqualToString:@"full"]) {
    text = hasTemp
      ? [NSString stringWithFormat:@"%.0f%% · %.0f°C · %@", cpuPct, tempC, memStr]
      : [NSString stringWithFormat:@"%.0f%% · %@", cpuPct, memStr];
  } else {
    text = hasTemp
      ? [NSString stringWithFormat:@"%.0f°C · %@", tempC, memStr]
      : [NSString stringWithFormat:@"%.0f%% · %@", cpuPct, memStr];
  }

  NSColor *dotColor = nil;
  if ((hasTemp && tempC >= 85.0) || [pressure isEqualToString:@"critical"]) {
    dotColor = [NSColor systemRedColor];
  } else if ((hasTemp && tempC >= 75.0) || [pressure isEqualToString:@"warn"]) {
    dotColor = [NSColor systemOrangeColor];
  }

  NSFont *font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium];
  if (dotColor) {
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] init];
    [attr appendAttributedString:[[NSAttributedString alloc] initWithString:@"● " attributes:@{
      NSForegroundColorAttributeName: dotColor,
      NSFontAttributeName: [NSFont systemFontOfSize:9.0],
    }]];
    [attr appendAttributedString:[[NSAttributedString alloc] initWithString:text attributes:@{
      NSFontAttributeName: font,
    }]];
    _statusItem.button.attributedTitle = attr;
  } else {
    _statusItem.button.attributedTitle = [[NSAttributedString alloc] initWithString:text attributes:@{
      NSFontAttributeName: font,
    }];
  }
}

- (NSMenuItem *)disabledInfoItem:(NSString *)title {
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
  item.enabled = NO;
  return item;
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
  [menu removeAllItems];
  NSDictionary *snap = _latestSnapshot;
  if (!snap) {
    [menu addItem:[self disabledInfoItem:@"正在采集系统状态..."]];
    return;
  }

  BOOL clamshell = [snap[@"clamshellClosed"] boolValue];
  NSString *hdr = clamshell ? @"Meon's Tools · 系统监控（合盖）" : @"Meon's Tools · 系统监控";
  [menu addItem:[self disabledInfoItem:hdr]];
  [menu addItem:[NSMenuItem separatorItem]];

  if (_restrictionsMetaReceived && _suiteActiveCount > 0) {
    NSString *disableTitle = _suiteActiveCount >= 3
      ? @"一键关闭：自动熄屏 / 虚拟屏 / 防休眠 (已全部开启)"
      : [NSString stringWithFormat:@"一键关闭：自动熄屏 / 虚拟屏 / 防休眠 (%ld/3 开启)", (long)_suiteActiveCount];
    NSMenuItem *disableItem = [[NSMenuItem alloc] initWithTitle:disableTitle
                                                         action:@selector(disableRemoteSuiteFromMenu:)
                                                  keyEquivalent:@""];
    disableItem.target = self;
    disableItem.toolTip = @"关闭自动熄屏、UU 自动虚拟屏与合盖防休眠";
    [menu addItem:disableItem];
  } else {
    NSMenuItem *enableItem = [[NSMenuItem alloc] initWithTitle:@"一键开启：自动熄屏 / 虚拟屏 / 防休眠"
                                                        action:@selector(enableRemoteSuiteFromMenu:)
                                                 keyEquivalent:@""];
    enableItem.target = self;
    enableItem.toolTip = @"开启自动熄屏、UU 自动虚拟屏与合盖防休眠";
    [menu addItem:enableItem];
  }

  [menu addItem:[NSMenuItem separatorItem]];

  NSDictionary *cpu = snap[@"cpu"] ?: @{};
  id cpuT = cpu[@"tempC"];
  id gpuT = cpu[@"gpuTempC"];
  NSMutableString *cpuLine = [NSMutableString stringWithFormat:@"CPU：%.0f%%", [cpu[@"totalPercent"] doubleValue]];
  if ([cpuT isKindOfClass:[NSNumber class]]) {
    [cpuLine appendFormat:@" · 温度 %.0f°C", [cpuT doubleValue]];
  }
  if ([gpuT isKindOfClass:[NSNumber class]]) {
    [cpuLine appendFormat:@" (GPU %.0f°C)", [gpuT doubleValue]];
  }
  [menu addItem:[self disabledInfoItem:cpuLine]];

  NSArray *fans = [snap[@"fans"] isKindOfClass:[NSArray class]] ? snap[@"fans"] : @[];
  NSDictionary *power = snap[@"power"] ?: @{};
  id sysW = power[@"systemWatts"];
  NSMutableArray *fpParts = [NSMutableArray array];
  if (fans.count > 0) {
    NSMutableArray *rpms = [NSMutableArray array];
    for (NSDictionary *f in fans) {
      [rpms addObject:[NSString stringWithFormat:@"%d", [f[@"rpm"] intValue]]];
    }
    [fpParts addObject:[NSString stringWithFormat:@"风扇 %@ RPM", [rpms componentsJoinedByString:@" / "]]];
  }
  if ([sysW isKindOfClass:[NSNumber class]]) {
    [fpParts addObject:[NSString stringWithFormat:@"功耗 %.1fW", [sysW doubleValue]]];
  }
  if (fpParts.count > 0) {
    [menu addItem:[self disabledInfoItem:[fpParts componentsJoinedByString:@" · "]]];
  }

  NSDictionary *mem = snap[@"memory"] ?: @{};
  uint64_t memUsed = [mem[@"usedBytes"] unsignedLongLongValue];
  uint64_t memTotal = [mem[@"totalBytes"] unsignedLongLongValue];
  uint64_t memCmprs = [mem[@"compressedBytes"] unsignedLongLongValue];
  uint64_t swapUsed = [mem[@"swapUsedBytes"] unsignedLongLongValue];
  NSString *pres = [mem[@"pressure"] isKindOfClass:[NSString class]] ? mem[@"pressure"] : @"normal";
  NSString *presLabel = [pres isEqualToString:@"critical"] ? @"紧张" : [pres isEqualToString:@"warn"] ? @"偏紧" : @"正常";
  [menu addItem:[self disabledInfoItem:[NSString stringWithFormat:@"内存：%@ / %@ · %@", FormatBytesCompact(memUsed), FormatBytesCompact(memTotal), presLabel]]];
  [menu addItem:[self disabledInfoItem:[NSString stringWithFormat:@"压缩 %@ · Swap %@", FormatBytesCompact(memCmprs), FormatBytesCompact(swapUsed)]]];

  NSDictionary *disk = snap[@"disk"] ?: @{};
  [menu addItem:[self disabledInfoItem:[NSString stringWithFormat:@"磁盘：可用 %@ / %@ (已用 %.0f%%)",
    FormatBytesCompact([disk[@"freeBytes"] unsignedLongLongValue]),
    FormatBytesCompact([disk[@"totalBytes"] unsignedLongLongValue]),
    [disk[@"usedPercent"] doubleValue]]]];

  NSDictionary *batt = snap[@"battery"] ?: @{};
  if ([batt[@"present"] boolValue]) {
    NSString *cs = [batt[@"chargeState"] isKindOfClass:[NSString class]] ? batt[@"chargeState"] : @"battery";
    NSString *csLabel = @"电池供电";
    if ([cs isEqualToString:@"charging"]) csLabel = @"充电中";
    else if ([cs isEqualToString:@"full"]) csLabel = @"已充满";
    else if ([cs isEqualToString:@"obc-hold"]) csLabel = @"优化充电暂停";
    else if ([cs isEqualToString:@"plugged-idle"]) csLabel = @"已插电";

    NSMutableString *bLine = [NSMutableString stringWithFormat:@"电池：%d%% · %@", [batt[@"percent"] intValue], csLabel];
    if ([batt[@"adapterWatts"] isKindOfClass:[NSNumber class]]) {
      [bLine appendFormat:@" · %dW PD", [batt[@"adapterWatts"] intValue]];
    }
    if ([batt[@"tempC"] isKindOfClass:[NSNumber class]]) {
      [bLine appendFormat:@" · %.1f°C", [batt[@"tempC"] doubleValue]];
    }
    [menu addItem:[self disabledInfoItem:bLine]];
  }

  NSArray *topCpu = [snap[@"topCpu"] isKindOfClass:[NSArray class]] ? snap[@"topCpu"] : @[];
  if (topCpu.count > 0) {
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self disabledInfoItem:@"高占用应用 (CPU · 点击可强制关闭)"]];
    for (NSDictionary *p in topCpu) {
      double gpuP = [p[@"gpuPercent"] doubleValue];
      NSString *title = gpuP >= 0.1
        ? [NSString stringWithFormat:@"  %@ · %.1f%% · GPU %.1f%% · %@",
            p[@"name"], [p[@"cpuPercent"] doubleValue], gpuP, FormatBytesCompact([p[@"memBytes"] unsignedLongLongValue])]
        : [NSString stringWithFormat:@"  %@ · %.1f%% · %@",
            p[@"name"], [p[@"cpuPercent"] doubleValue], FormatBytesCompact([p[@"memBytes"] unsignedLongLongValue])];
      if ([p[@"canKill"] boolValue]) {
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(confirmForceQuitFromMenu:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = p;
        item.toolTip = @"点击二次确认后强制关闭该应用";
        [menu addItem:item];
      } else {
        [menu addItem:[self disabledInfoItem:title]];
      }
    }
  }

  NSArray *topMem = [snap[@"topMem"] isKindOfClass:[NSArray class]] ? snap[@"topMem"] : @[];
  if (topMem.count > 0) {
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self disabledInfoItem:@"高占用应用 (内存 · 点击可强制关闭)"]];
    for (NSDictionary *p in topMem) {
      double gpuP = [p[@"gpuPercent"] doubleValue];
      NSString *title = gpuP >= 0.1
        ? [NSString stringWithFormat:@"  %@ · %@ · %.1f%% · GPU %.1f%%",
            p[@"name"], FormatBytesCompact([p[@"memBytes"] unsignedLongLongValue]), [p[@"cpuPercent"] doubleValue], gpuP]
        : [NSString stringWithFormat:@"  %@ · %@ · %.1f%%",
            p[@"name"], FormatBytesCompact([p[@"memBytes"] unsignedLongLongValue]), [p[@"cpuPercent"] doubleValue]];
      if ([p[@"canKill"] boolValue]) {
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(confirmForceQuitFromMenu:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = p;
        item.toolTip = @"点击二次确认后强制关闭该应用";
        [menu addItem:item];
      } else {
        [menu addItem:[self disabledInfoItem:title]];
      }
    }
  }

  NSArray *sessionProcs = [snap[@"sessionProcs"] isKindOfClass:[NSArray class]] ? snap[@"sessionProcs"] : @[];
  [menu addItem:[NSMenuItem separatorItem]];
  if (sessionProcs.count == 0) {
    [menu addItem:[self disabledInfoItem:@"会话监控 (当前无运行中进程)"]];
  } else {
    [menu addItem:[self disabledInfoItem:[NSString stringWithFormat:@"会话监控 (%lu 个运行中 · 点击一键关闭)", (unsigned long)sessionProcs.count]]];
    NSMutableArray<NSString *> *convOrder = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *convGroups = [NSMutableDictionary dictionary];
    for (NSDictionary *sp in sessionProcs) {
      NSString *convId = [sp[@"conversationId"] isKindOfClass:[NSString class]] ? sp[@"conversationId"] : @"";
      if (convId.length == 0) continue;
      NSMutableArray *arr = convGroups[convId];
      if (!arr) {
        arr = [NSMutableArray array];
        convGroups[convId] = arr;
        [convOrder addObject:convId];
      }
      [arr addObject:sp];
    }

    NSUInteger rendered = 0;
    for (NSString *convId in convOrder) {
      if (rendered >= 10) break;
      NSDictionary *meta = [_sessionMeta[convId] isKindOfClass:[NSDictionary class]] ? _sessionMeta[convId] : nil;
      NSString *rawTitle = [meta[@"title"] isKindOfClass:[NSString class]] ? meta[@"title"] : @"";
      NSString *shortId = SafeTruncateString(convId, 8);
      NSString *convTitle = rawTitle.length > 0 ? rawTitle : [NSString stringWithFormat:@"会话 %@", shortId];
      if (convTitle.length > 26) {
        convTitle = SafeTruncateWithEllipsis(convTitle, 26);
      }
      NSString *runState = [meta[@"runState"] isKindOfClass:[NSString class]] ? meta[@"runState"] : @"";
      NSString *stateSuffix = [runState isEqualToString:@"running"]
        ? @" · 运行中"
        : ([runState isEqualToString:@"idle"] ? @" · 空闲" : @"");
      [menu addItem:[self disabledInfoItem:[NSString stringWithFormat:@"  %@%@", convTitle, stateSuffix]]];

      for (NSDictionary *sp in convGroups[convId]) {
        if (rendered >= 10) break;
        NSString *label = FormatSessionProcLabel(sp[@"command"], sp[@"name"]);
        double cpuP = [sp[@"cpuPercent"] doubleValue];
        double gpuP = [sp[@"gpuPercent"] doubleValue];
        uint64_t memB = [sp[@"memBytes"] unsignedLongLongValue];
        NSString *itemTitle = [NSString stringWithFormat:@"    %@ · CPU %.1f%% · GPU %.1f%% · %@",
          label, cpuP, gpuP, FormatBytesCompact(memB)];
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:itemTitle
                                                      action:@selector(killSessionProcFromMenu:)
                                               keyEquivalent:@""];
        item.target = self;
        item.representedObject = @{
          @"conversationId": convId,
          @"pids": [sp[@"pids"] isKindOfClass:[NSArray class]] ? sp[@"pids"] : @[],
          @"label": label,
        };
        item.toolTip = @"点击一键关闭该会话进程";
        [menu addItem:item];
        rendered++;
      }
    }
  }

  [menu addItem:[NSMenuItem separatorItem]];
  NSMenuItem *refreshItem = [[NSMenuItem alloc] initWithTitle:@"立即刷新" action:@selector(refreshNow:) keyEquivalent:@""];
  refreshItem.target = self;
  [menu addItem:refreshItem];
}

- (void)confirmForceQuitFromMenu:(NSMenuItem *)sender {
  NSDictionary *proc = [sender.representedObject isKindOfClass:[NSDictionary class]] ? sender.representedObject : nil;
  NSString *name = [proc[@"name"] isKindOfClass:[NSString class]] ? proc[@"name"] : @"";
  if (name.length == 0 || IsProtectedSystemGroup(name)) return;

  double cpuPct = [proc[@"cpuPercent"] doubleValue];
  uint64_t memBytes = [proc[@"memBytes"] unsignedLongLongValue];
  int procs = [proc[@"procs"] intValue];
  NSArray *pids = [proc[@"pids"] isKindOfClass:[NSArray class]] ? proc[@"pids"] : @[];

  if (@available(macOS 14.0, *)) {
    [NSApp activate];
  } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
  }

  NSAlert *alert = [[NSAlert alloc] init];
  alert.alertStyle = NSAlertStyleWarning;
  alert.messageText = [NSString stringWithFormat:@"是否强制关闭「%@」？", name];
  NSMutableString *info = [NSMutableString stringWithFormat:@"当前占用 CPU %.1f%% · 内存 %@（%d 个进程），未保存的数据可能会丢失。",
    cpuPct, FormatBytesCompact(memBytes), procs];
  if ([name isEqualToString:@"UURemote"]) {
    [info appendString:@"\n\n注意：强制关闭 UURemote 将立即断开当前远程桌面连接。"];
  } else if ([name isEqualToString:@"Antigravity"]) {
    [info appendString:@"\n\n注意：强制关闭 Antigravity 将立即退出当前 IDE 窗口。"];
  }
  alert.informativeText = info;

  NSButton *killBtn = [alert addButtonWithTitle:@"强制关闭"];
  if (@available(macOS 11.0, *)) {
    killBtn.hasDestructiveAction = YES;
  }
  [alert addButtonWithTitle:@"取消"];

  NSModalResponse resp = [alert runModal];
  if (resp == NSAlertFirstButtonReturn) {
    [self forceQuitGroupNamed:name pids:pids];
  }
}

- (void)forceQuitGroupNamed:(NSString *)name pids:(NSArray *)requestedPids {
  NSString *trimmedName = [name isKindOfClass:[NSString class]]
    ? [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
    : @"";
  if (trimmedName.length == 0 || IsProtectedSystemGroup(trimmedName)) {
    EmitJsonLine(@{
      @"type": @"force-quit-result",
      @"ok": @NO,
      @"name": trimmedName,
      @"killed": @0,
      @"message": @"系统保护进程不允许强制关闭",
    });
    return;
  }

  NSString *targetName = [trimmedName copy];
  BOOL hasExplicitPids = [requestedPids isKindOfClass:[NSArray class]] && requestedPids.count > 0;
  NSArray *reqCopy = hasExplicitPids ? [requestedPids copy] : @[];
  pid_t parentPid = _parentPid;

  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    uid_t myUid = getuid();
    pid_t myPid = getpid();
    NSMutableSet<NSNumber *> *targetPids = [NSMutableSet set];

    if (hasExplicitPids) {
      for (id obj in reqCopy) {
        pid_t p = 0;
        if ([obj isKindOfClass:[NSNumber class]]) {
          p = (pid_t)[(NSNumber *)obj intValue];
        } else if ([obj isKindOfClass:[NSString class]]) {
          p = (pid_t)[(NSString *)obj intValue];
        }
        if (p > 1 && IsVerifiedKillablePid(p, myUid, myPid, parentPid, targetName)) {
          [targetPids addObject:@(p)];
        }
      }
    } else {
      int est = proc_listallpids(NULL, 0);
      if (est > 0) {
        int cap = est + 128;
        pid_t *all = (pid_t *)calloc((size_t)cap, sizeof(pid_t));
        if (all) {
          int n = proc_listallpids(all, cap * (int)sizeof(pid_t));
          if (n > cap) n = cap;
          for (int i = 0; i < n; i++) {
            pid_t p = all[i];
            if (IsVerifiedKillablePid(p, myUid, myPid, parentPid, targetName)) {
              [targetPids addObject:@(p)];
            }
          }
          free(all);
        }
      }
    }

    int signaled = 0;
    for (NSNumber *pidNum in targetPids) {
      pid_t p = (pid_t)[pidNum intValue];
      if (kill(p, SIGTERM) == 0) {
        signaled += 1;
      }
    }

    if (signaled > 0) {
      usleep(250000);
      for (NSNumber *pidNum in targetPids) {
        pid_t p = (pid_t)[pidNum intValue];
        if (kill(p, 0) == 0 && IsVerifiedKillablePid(p, myUid, myPid, parentPid, targetName)) {
          kill(p, SIGKILL);
        }
      }
    }

    dispatch_async(dispatch_get_main_queue(), ^{
      BOOL ok = signaled > 0;
      NSString *msg = ok
        ? [NSString stringWithFormat:@"已强制关闭「%@」（%d 个进程）", targetName, signaled]
        : [NSString stringWithFormat:@"未找到可关闭的「%@」用户进程", targetName];
      EmitJsonLine(@{
        @"type": @"force-quit-result",
        @"ok": @(ok),
        @"name": targetName,
        @"killed": @(signaled),
        @"message": msg,
      });
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(300 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        if (!self.stopping) {
          [self sampleAndEmit];
        }
      });
    });
  });
}

- (void)killSessionProcForConversation:(NSString *)conversationId pids:(NSArray *)candidatePids label:(NSString *)label {
  NSString *targetConvId = [conversationId isKindOfClass:[NSString class]]
    ? [conversationId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
    : @"";
  NSString *displayLabel = ([label isKindOfClass:[NSString class]] && label.length > 0) ? label : @"会话进程";
  if (targetConvId.length == 0) {
    EmitJsonLine(@{
      @"type": @"session-kill-result",
      @"ok": @NO,
      @"conversationId": @"",
      @"killed": @0,
      @"message": @"缺少会话 ID，无法关闭会话进程",
    });
    return;
  }

  NSArray *pidsCopy = [candidatePids isKindOfClass:[NSArray class]] ? [candidatePids copy] : @[];
  pid_t parentPid = _parentPid;
  int argmax = ReadKernArgmax();
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    uid_t myUid = getuid();
    pid_t myPid = getpid();
    NSMutableData *scratchBuf = [NSMutableData dataWithLength:(NSUInteger)argmax];
    NSMutableOrderedSet<NSNumber *> *targetPids = [NSMutableOrderedSet orderedSet];

    for (id item in pidsCopy) {
      if ([item isKindOfClass:[NSNumber class]]) {
        pid_t p = (pid_t)[(NSNumber *)item intValue];
        if (IsVerifiedKillableSessionPid(p, myUid, myPid, parentPid, targetConvId, argmax, scratchBuf)) {
          [targetPids addObject:@(p)];
        }
      }
    }

    if (targetPids.count > 0) {
      int est = proc_listallpids(NULL, 0);
      if (est > 0) {
        int cap = est + 128;
        pid_t *all = (pid_t *)calloc((size_t)cap, sizeof(pid_t));
        if (all) {
          int n = proc_listallpids(all, cap * (int)sizeof(pid_t));
          if (n > cap) n = cap;
          for (int i = 0; i < n; i++) {
            pid_t p = all[i];
            if ([targetPids containsObject:@(p)]) continue;
            struct proc_bsdinfo bsdInfo;
            memset(&bsdInfo, 0, sizeof(bsdInfo));
            if (proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &bsdInfo, (int)sizeof(bsdInfo)) > 0 &&
                [targetPids containsObject:@(bsdInfo.pbi_ppid)] &&
                IsVerifiedKillableSessionPid(p, myUid, myPid, parentPid, targetConvId, argmax, scratchBuf)) {
              [targetPids addObject:@(p)];
            }
          }
          free(all);
        }
      }
    }

    int signaled = 0;
    for (NSNumber *pidNum in targetPids) {
      pid_t p = (pid_t)[pidNum intValue];
      if (kill(p, SIGTERM) == 0) {
        signaled += 1;
      }
    }

    if (signaled > 0) {
      usleep(250000);
      for (NSNumber *pidNum in targetPids) {
        pid_t p = (pid_t)[pidNum intValue];
        if (kill(p, 0) == 0 && IsVerifiedKillableSessionPid(p, myUid, myPid, parentPid, targetConvId, argmax, scratchBuf)) {
          kill(p, SIGKILL);
        }
      }
    }

    dispatch_async(dispatch_get_main_queue(), ^{
      BOOL ok = signaled > 0;
      NSString *msg = ok
        ? [NSString stringWithFormat:@"已关闭「%@」（%d 个进程）", displayLabel, signaled]
        : [NSString stringWithFormat:@"未找到可关闭的会话进程「%@」", displayLabel];
      EmitJsonLine(@{
        @"type": @"session-kill-result",
        @"ok": @(ok),
        @"conversationId": targetConvId,
        @"killed": @(signaled),
        @"message": msg,
      });
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(300 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        if (!self.stopping) {
          [self sampleAndEmit];
        }
      });
    });
  });
}

- (void)refreshNow:(id)sender {
  (void)sender;
  [self sampleAndEmit];
}

- (void)enableRemoteSuiteFromMenu:(id)sender {
  (void)sender;
  EmitJsonLine(@{
    @"type": @"menu-action",
    @"action": @"remote-suite-enable",
  });
}

- (void)disableRemoteSuiteFromMenu:(id)sender {
  (void)sender;
  EmitJsonLine(@{
    @"type": @"menu-action",
    @"action": @"remote-suite-disable",
  });
}

- (void)killSessionProcFromMenu:(NSMenuItem *)sender {
  NSDictionary *info = [sender.representedObject isKindOfClass:[NSDictionary class]] ? sender.representedObject : nil;
  NSString *convId = [info[@"conversationId"] isKindOfClass:[NSString class]] ? info[@"conversationId"] : @"";
  NSArray *pids = [info[@"pids"] isKindOfClass:[NSArray class]] ? info[@"pids"] : @[];
  NSString *label = [info[@"label"] isKindOfClass:[NSString class]] ? info[@"label"] : @"会话进程";
  if (convId.length == 0) return;
  [self killSessionProcForConversation:convId pids:pids label:label];
}

- (void)sampleAndEmit {
  if (_stopping) return;
  NSDictionary *snap = [_collector collectSnapshot];
  _latestSnapshot = snap;
  [self updateStatusItemTitle];
  EmitJsonLine(snap);
}

- (void)rescheduleSampleTimer {
  [_sampleTimer invalidate];
  _sampleTimer = [NSTimer scheduledTimerWithTimeInterval:(NSTimeInterval)_intervalSeconds
                                                 repeats:YES
                                                   block:^(__unused NSTimer *t) {
    [self sampleAndEmit];
  }];
}

- (void)handleCommand:(NSDictionary *)cmd {
  NSString *op = [cmd[@"cmd"] isKindOfClass:[NSString class]] ? cmd[@"cmd"] : @"";
  if ([op isEqualToString:@"quit"]) {
    [self stopAndExit];
    return;
  }
  if ([op isEqualToString:@"probe"]) {
    [self sampleAndEmit];
    return;
  }
  if ([op isEqualToString:@"force-quit"]) {
    NSString *name = [cmd[@"name"] isKindOfClass:[NSString class]] ? cmd[@"name"] : @"";
    NSArray *pids = [cmd[@"pids"] isKindOfClass:[NSArray class]] ? cmd[@"pids"] : nil;
    [self forceQuitGroupNamed:name pids:pids];
    return;
  }
  if ([op isEqualToString:@"kill-session-proc"]) {
    NSString *conversationId = [cmd[@"conversationId"] isKindOfClass:[NSString class]] ? cmd[@"conversationId"] : @"";
    NSArray *pids = [cmd[@"pids"] isKindOfClass:[NSArray class]] ? cmd[@"pids"] : @[];
    NSString *label = [cmd[@"label"] isKindOfClass:[NSString class]] ? cmd[@"label"] : @"";
    [self killSessionProcForConversation:conversationId pids:pids label:label];
    return;
  }
  if ([op isEqualToString:@"set-menu-meta"]) {
    if ([cmd[@"sessions"] isKindOfClass:[NSDictionary class]]) {
      _sessionMeta = [cmd[@"sessions"] copy];
    }
    if ([cmd[@"restrictions"] isKindOfClass:[NSDictionary class]]) {
      NSDictionary *r = cmd[@"restrictions"];
      _restrictionsMetaReceived = YES;
      _activeRestrictionsCount = [r[@"activeCount"] integerValue];
      _suiteActiveCount = [r[@"suiteActiveCount"] integerValue];
      _hasRestrictionsSnapshot = [r[@"hasSnapshot"] boolValue];
    }
    return;
  }
  if ([op isEqualToString:@"configure"]) {
    if ([cmd[@"intervalSeconds"] isKindOfClass:[NSNumber class]]) {
      NSInteger nextInt = MAX(2, MIN(60, [cmd[@"intervalSeconds"] integerValue]));
      if (nextInt != _intervalSeconds) {
        _intervalSeconds = nextInt;
        [self rescheduleSampleTimer];
      }
    }
    if ([cmd[@"showMenuBar"] isKindOfClass:[NSNumber class]]) {
      _showMenuBar = [cmd[@"showMenuBar"] boolValue];
    }
    if ([cmd[@"menuBarMode"] isKindOfClass:[NSString class]]) {
      _menuBarMode = [cmd[@"menuBarMode"] isEqualToString:@"full"] ? @"full" : @"compact";
    }
    [self ensureStatusItem];
    [self sampleAndEmit];
  }
}

- (void)startStdinReader {
  dispatch_queue_t q = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
  dispatch_async(q, ^{
    char *line = NULL;
    size_t lineCap = 0;
    ssize_t nread = 0;
    while (!self.stopping && (nread = getline(&line, &lineCap, stdin)) > 0) {
      @autoreleasepool {
        size_t len = (size_t)nread;
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) {
          len--;
        }
        if (len == 0) continue;
        NSData *data = [NSData dataWithBytes:line length:len];
        if (!data) continue;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([obj isKindOfClass:[NSDictionary class]]) {
          NSDictionary *cmdCopy = [(NSDictionary *)obj copy];
          dispatch_async(dispatch_get_main_queue(), ^{
            [self handleCommand:cmdCopy];
          });
        }
      }
    }
    if (line) {
      free(line);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
      [self stopAndExit];
    });
  });
}

- (void)start {
  [self ensureStatusItem];
  // Take initial baseline so first emitted sample has real CPU & per-process deltas
  [_collector collectSnapshot];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(200 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
    if (!self.stopping) {
      [self sampleAndEmit];
    }
  });

  [self rescheduleSampleTimer];

  if (_parentPid > 0) {
    _watchdogTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(__unused NSTimer *t) {
      if (kill(self.parentPid, 0) != 0 && errno == ESRCH) {
        [self stopAndExit];
      }
    }];
  }

  [self startStdinReader];
}

- (void)stopAndExit {
  if (_stopping) return;
  _stopping = YES;
  for (dispatch_source_t src in _signalSources) {
    dispatch_source_cancel(src);
  }
  [_signalSources removeAllObjects];
  [_sampleTimer invalidate];
  _sampleTimer = nil;
  [_watchdogTimer invalidate];
  _watchdogTimer = nil;
  if (_statusItem) {
    [[NSStatusBar systemStatusBar] removeStatusItem:_statusItem];
    _statusItem = nil;
    _statusMenu = nil;
  }
  [NSApp terminate:nil];
}

@end

static SysMonitorDaemon *gDaemon = nil;

int main(int argc, const char *argv[]) {
  signal(SIGPIPE, SIG_IGN);
  @autoreleasepool {
    BOOL probeMode = NO;
    BOOL daemonMode = NO;
    pid_t parentPid = 0;
    NSInteger intervalSeconds = 5;
    BOOL showMenuBar = YES;
    NSString *menuBarMode = @"compact";

    for (int i = 1; i < argc; i++) {
      if (strcmp(argv[i], "--probe") == 0) {
        probeMode = YES;
      } else if (strcmp(argv[i], "--daemon") == 0) {
        daemonMode = YES;
      } else if (strcmp(argv[i], "--parent-pid") == 0 && i + 1 < argc) {
        parentPid = (pid_t)atoi(argv[++i]);
      } else if (strcmp(argv[i], "--interval") == 0 && i + 1 < argc) {
        intervalSeconds = atoi(argv[++i]);
      } else if (strcmp(argv[i], "--menubar") == 0 && i + 1 < argc) {
        showMenuBar = atoi(argv[++i]) != 0;
      } else if (strcmp(argv[i], "--menubar-mode") == 0 && i + 1 < argc) {
        menuBarMode = [NSString stringWithUTF8String:argv[++i]] ?: @"compact";
      }
    }

    if (probeMode || !daemonMode) {
      SysMonitorCollector *collector = [[SysMonitorCollector alloc] init];
      collector.probeMode = YES;
      collector.ignoredParentPid = parentPid;
      [collector collectSnapshot];
      usleep(180000);
      NSDictionary *snap = [collector collectSnapshot];
      EmitJsonLine(snap);
      return 0;
    }

    signal(SIGTERM, SIG_IGN);
    signal(SIGINT, SIG_IGN);
    signal(SIGHUP, SIG_IGN);

    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    gDaemon = [[SysMonitorDaemon alloc] initWithParentPid:parentPid
                                          intervalSeconds:intervalSeconds
                                              showMenuBar:showMenuBar
                                              menuBarMode:menuBarMode];

    NSMutableArray<dispatch_source_t> *sigSources = [NSMutableArray array];
    int sigs[3] = { SIGTERM, SIGINT, SIGHUP };
    for (int i = 0; i < 3; i++) {
      dispatch_source_t sigSrc = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, (uintptr_t)sigs[i], 0, dispatch_get_main_queue());
      if (sigSrc) {
        dispatch_source_set_event_handler(sigSrc, ^{
          [gDaemon stopAndExit];
        });
        dispatch_resume(sigSrc);
        [sigSources addObject:sigSrc];
      }
    }
    gDaemon.signalSources = sigSources;

    [gDaemon start];
    [NSApp run];
  }
  return 0;
}
