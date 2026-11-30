#import <UIKit/UIKit.h>
#import <Preferences/PSTableCell.h>
#import <objc/runtime.h>
#import <stdio.h>
#import <time.h>

@interface PSViewController : UIViewController
- (id)initForContentSize:(CGSize)size;
@end

@interface PSListController : UIViewController
- (id)specifierAtIndexPath:(NSIndexPath *)indexPath;
- (void)pushController:(id)controller;
@end

static IMP pxPreviousIMP = NULL;
static NSString *pxLogPath = nil;

// Diagnostic build: log the selected cell and specifier resolution for the
// cold-start tap path.
static void pxLog(const char *fmt, ...) {
    if (!pxLogPath) {
        // Keep the diagnostic log in the device-wide mobile preferences directory.
        pxLogPath = @"/var/mobile/Library/Preferences/pxfix.log";
    }
    char body[1024];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(body, sizeof(body), fmt, ap);
    va_end(ap);

    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    char line[1200];
    snprintf(line, sizeof(line), "[%ld.%03ld] %s\n", (long)ts.tv_sec, ts.tv_nsec / 1000000, body);

    FILE *f = fopen([pxLogPath fileSystemRepresentation], "a");
    if (!f) return;
    fputs(line, f);
    fclose(f);
}

static Class pxDetailClass(id spec) {
    if (!spec) return Nil;
    Class cls = Nil;
    @try {
        id detail = [(id)spec propertyForKey:@"detail"];
        pxLog("  detail value=%s class=%s", detail ? [[detail description] UTF8String] : "(nil)",
              detail ? class_getName([detail class]) : "-");
        if ([detail isKindOfClass:[NSString class]] && [(NSString *)detail length] > 0) {
            cls = NSClassFromString((NSString *)detail);
        }
    } @catch (NSException *e) {
        pxLog("  EXCEPTION in propertyForKey: %s", [[e description] UTF8String]);
        cls = Nil;
    }
    pxLog("  resolved class=%s", cls ? class_getName(cls) : "(nil)");
    return cls;
}

static id pxSpecifierForTap(id host, UITableView *tv, NSIndexPath *ip) {
    UITableViewCell *cell = nil;
    id spec = nil;
    @try {
        cell = [tv cellForRowAtIndexPath:ip];
        if ([cell isKindOfClass:[PSTableCell class]]) {
            spec = ((PSTableCell *)cell).specifier;
        } else if ([cell respondsToSelector:@selector(specifier)]) {
            spec = [cell performSelector:@selector(specifier)];
        }
    } @catch (NSException *e) {
        pxLog("  cell lookup exception: %s", [[e description] UTF8String]);
    }
    pxLog("  indexPath section=%ld row=%ld cell=%s cellSpecifier=%p",
          (long)[ip section], (long)[ip row], cell ? class_getName([cell class]) : "(nil)", spec);
    if (spec) return spec;

    @try {
        spec = [(id)host specifierAtIndexPath:ip];
    } @catch (NSException *e) {
        pxLog("  EXCEPTION specifierAtIndexPath: %s", [[e description] UTF8String]);
    }
    pxLog("  indexPath fallback specifier=%p", spec);
    return spec;
}

static void pxHandle(id host, UITableView *tv, NSIndexPath *ip, NSUInteger attempt, id cachedSpec);

static void pxHandle(id host, UITableView *tv, NSIndexPath *ip, NSUInteger attempt, id cachedSpec) {
    @autoreleasepool {
        pxLog("tap section=%ld row=%ld attempt=%lu host=%s", (long)[ip section], (long)[ip row],
              (unsigned long)attempt, class_getName([host class]));

        id nc = nil;
        @try {
            nc = [(UIViewController *)host navigationController];
        } @catch (NSException *e) {}
        pxLog("  navigationController=%s view.window=%s", nc ? "yes" : "nil",
              [(UIViewController *)host view].window ? "yes" : "nil");

        id spec = cachedSpec ?: pxSpecifierForTap(host, tv, ip);
        Class cls = pxDetailClass(spec);

        if (!spec || !cls) {
            if (attempt < 30) {
                pxLog("  -> retry %lu", (unsigned long)(attempt + 1));
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    pxHandle(host, tv, ip, attempt + 1, spec);
                });
            } else {
                pxLog("  -> GAVE UP (no specifier/class)");
                [tv deselectRowAtIndexPath:ip animated:YES];
            }
            return;
        }

        CGSize size = {0, 0};
        @try {
            size = [(UIViewController *)host view].bounds.size;
        } @catch (NSException *e) {}
        if (size.width <= 0 || size.height <= 0) {
            size = [UIScreen mainScreen].bounds.size;
        }
        pxLog("  size=%.0fx%.0f", size.width, size.height);

        PSViewController *vc = nil;
        @try {
            vc = [[cls alloc] initForContentSize:size];
        } @catch (NSException *e) {
            pxLog("  EXCEPTION alloc/init: %s", [[e description] UTF8String]);
            vc = nil;
        }
        pxLog("  controller=%s", vc ? class_getName([vc class]) : "(nil)");

        if (!vc) {
            pxLog("  -> GAVE UP (no controller)");
            [tv deselectRowAtIndexPath:ip animated:YES];
            return;
        }

        @try {
            if ([vc respondsToSelector:@selector(setSpecifier:)])
                [(id)vc performSelector:@selector(setSpecifier:) withObject:spec];
            if ([vc respondsToSelector:@selector(setParentController:)])
                [(id)vc performSelector:@selector(setParentController:) withObject:host];
        } @catch (NSException *e) {
            pxLog("  EXCEPTION setSpecifier/parent: %s", [[e description] UTF8String]);
        }

        pxLog("  calling pushController");
        @try {
            [(id)host pushController:vc];
            pxLog("  pushController returned");
        } @catch (NSException *e) {
            pxLog("  EXCEPTION pushController: %s", [[e description] UTF8String]);
        }

        [tv deselectRowAtIndexPath:ip animated:NO];

        @try {
            UINavigationController *nvc = [(UIViewController *)host navigationController];
            pxLog("  nav depth after push=%lu top=%s", (unsigned long)[[nvc viewControllers] count],
                  nvc.topViewController ? class_getName([nvc.topViewController class]) : "(nil)");
        } @catch (NSException *e) {
            pxLog("  nav inspect failed");
        }
    }
}

static void pxDidSelect(id self, SEL _cmd, UITableView *tv, NSIndexPath *ip) {
    pxHandle(self, tv, ip, 0, nil);
}

static BOOL pxInstall(void) {
    Class cls = objc_getClass("PXSettingsListController");
    pxLog("install: class=%s", cls ? "found" : "missing");
    if (!cls) return NO;

    SEL sel = @selector(tableView:didSelectRowAtIndexPath:);
    Method m = class_getInstanceMethod(cls, sel);
    pxLog("install: method=%s", m ? "found" : "missing");
    if (!m) return NO;

    if (method_getImplementation(m) == (IMP)pxDidSelect) {
        pxLog("install: already hooked");
        return YES;
    }

    pxPreviousIMP = method_setImplementation(m, (IMP)pxDidSelect);
    pxLog("install: HOOKED, previous=%p", (void *)pxPreviousIMP);
    return YES;
}

static void pxRetry(NSUInteger remaining) {
    if (pxInstall() || remaining == 0) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        pxRetry(remaining - 1);
    });
}

__attribute__((constructor)) static void pxInit(void) {
    pxLog("=== PXSettingsFix 1.1.2 loaded, log=/var/mobile/Library/Preferences/pxfix.log");
    pxInstall();
    dispatch_async(dispatch_get_main_queue(), ^{
        pxRetry(150);
    });
}
