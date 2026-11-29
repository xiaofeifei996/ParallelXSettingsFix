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

static void pxDidSelect(id self, SEL _cmd, UITableView *tv, NSIndexPath *ip) {
    @autoreleasepool {
        id spec = nil;
        @try {
            spec = [(id)self specifierAtIndexPath:ip];
        } @catch (NSException *e) {
            spec = nil;
        }

        if (!spec) {
            [(id)tv deselectRowAtIndexPath:ip animated:YES];
            return;
        }

        NSString *detail = nil;
        @try {
            detail = [(id)spec propertyForKey:@"detail"];
        } @catch (NSException *e) {
            detail = nil;
        }

        Class cls = detail ? NSClassFromString(detail) : Nil;
        if (cls) {
            PSViewController *vc = [[cls alloc] initForContentSize:[(id)self view].bounds.size];
            if (vc) {
                @try {
                    if ([vc respondsToSelector:@selector(setSpecifier:)])
                        [(id)vc performSelector:@selector(setSpecifier:) withObject:spec];
                    if ([vc respondsToSelector:@selector(setParentController:)])
                        [(id)vc performSelector:@selector(setParentController:) withObject:self];
                    [(id)self pushController:vc];
                } @catch (NSException *e) {
                }
            }
        }
        [(id)tv deselectRowAtIndexPath:ip animated:NO];
    }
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

static void pxRetry(NSUInteger remaining);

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
