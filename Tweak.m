#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface PSViewController : UIViewController
- (id)initForContentSize:(CGSize)size;
@end

@interface PSListController : UIViewController
- (id)specifierAtIndexPath:(NSIndexPath *)indexPath;
- (void)selectSpecifier:(id)specifier;
- (void)pushController:(id)controller;
@end

static IMP pxPreviousIMP = NULL;

// Resolve the detail controller class for a specifier, defensively: the
// bundle's specifier dictionary can be incomplete on a cold start.
static Class pxDetailClass(id spec) {
    if (!spec) return Nil;
    Class cls = Nil;
    @try {
        id detail = [(id)spec propertyForKey:@"detail"];
        if ([detail isKindOfClass:[NSString class]] && [(NSString *)detail length] > 0) {
            cls = NSClassFromString((NSString *)detail);
        }
    } @catch (NSException *e) {
        cls = Nil;
    }
    return cls;
}

static void pxHandle(id host, UITableView *tv, NSIndexPath *ip, NSUInteger attempt);

static void pxHandle(id host, UITableView *tv, NSIndexPath *ip, NSUInteger attempt) {
    @autoreleasepool {
        id spec = nil;
        @try {
            spec = [(id)host specifierAtIndexPath:ip];
        } @catch (NSException *e) {
            spec = nil;
        }

        BOOL ready = spec && pxDetailClass(spec) != Nil;

        // Cold start: the row's specifier is not materialised yet, so retry
        // briefly rather than swallowing the tap.
        if (!ready) {
            if (attempt < 12) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    pxHandle(host, tv, ip, attempt + 1);
                });
            } else {
                [tv deselectRowAtIndexPath:ip animated:YES];
            }
            return;
        }

        // Deselect first: the original crash came from PSListController
        // re-resolving the row index inside its selection handling.
        [tv deselectRowAtIndexPath:ip animated:NO];

        // Hand the specifier straight to PSListController. This bypasses the
        // row-index lookup that dereferences a nil specifier on iOS 16.4 and
        // performs the push with Apple's own timing.
        BOOL pushed = NO;
        if ([host respondsToSelector:@selector(selectSpecifier:)]) {
            @try {
                [(id)host selectSpecifier:spec];
                pushed = YES;
            } @catch (NSException *e) {
                pushed = NO;
            }
        }

        if (pushed) return;

        Class cls = pxDetailClass(spec);
        CGSize size = [(UIViewController *)host view].bounds.size;
        if (size.width <= 0 || size.height <= 0) size = [UIScreen mainScreen].bounds.size;

        PSViewController *vc = nil;
        @try {
            vc = [[cls alloc] initForContentSize:size];
        } @catch (NSException *e) {
            vc = nil;
        }
        if (!vc) return;

        @try {
            if ([vc respondsToSelector:@selector(setSpecifier:)])
                [(id)vc performSelector:@selector(setSpecifier:) withObject:spec];
            if ([vc respondsToSelector:@selector(setParentController:)])
                [(id)vc performSelector:@selector(setParentController:) withObject:host];
            [(id)host pushController:vc];
        } @catch (NSException *e) {}
    }
}

static void pxDidSelect(id self, SEL _cmd, UITableView *tv, NSIndexPath *ip) {
    pxHandle(self, tv, ip, 0);
}

static BOOL pxInstall(void) {
    Class cls = objc_getClass("PXSettingsListController");
    if (!cls) return NO;

    SEL sel = @selector(tableView:didSelectRowAtIndexPath:);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;

    if (method_getImplementation(m) == (IMP)pxDidSelect) return YES;

    pxPreviousIMP = method_setImplementation(m, (IMP)pxDidSelect);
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
    pxInstall();
    dispatch_async(dispatch_get_main_queue(), ^{
        pxRetry(150);
    });
}
