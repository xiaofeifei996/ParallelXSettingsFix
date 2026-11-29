#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface PSViewController : UIViewController
- (id)initForContentSize:(CGSize)size;
@end

@interface PSListController : UIViewController
- (id)specifierAtIndexPath:(NSIndexPath *)indexPath;
- (void)pushController:(id)controller;
@end

static IMP pxPreviousIMP = NULL;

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

        Class cls = pxDetailClass(spec);

        // Cold start: rows are not materialised yet. Retry briefly instead of
        // swallowing the tap, then give up quietly.
        if (!spec || !cls) {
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

        CGSize size = {0, 0};
        @try {
            size = [(UIViewController *)host view].bounds.size;
        } @catch (NSException *e) {}
        if (size.width <= 0 || size.height <= 0) {
            size = [UIScreen mainScreen].bounds.size;
        }

        PSViewController *vc = nil;
        @try {
            vc = [[cls alloc] initForContentSize:size];
        } @catch (NSException *e) {
            vc = nil;
        }

        if (!vc) {
            [tv deselectRowAtIndexPath:ip animated:YES];
            return;
        }

        @try {
            if ([vc respondsToSelector:@selector(setSpecifier:)])
                [(id)vc performSelector:@selector(setSpecifier:) withObject:spec];
            if ([vc respondsToSelector:@selector(setParentController:)])
                [(id)vc performSelector:@selector(setParentController:) withObject:host];
            [(id)host pushController:vc];
        } @catch (NSException *e) {}

        [tv deselectRowAtIndexPath:ip animated:NO];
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
