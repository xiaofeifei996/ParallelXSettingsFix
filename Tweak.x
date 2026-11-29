#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface PSViewController : UIViewController
- (id)initForContentSize:(CGSize)size;
@end

@interface PSListController : UIViewController
@property (nonatomic, retain) UITableView *table;
- (id)specifierAtIndexPath:(NSIndexPath *)indexPath;
- (void)pushController:(id)controller;
@end

@interface PXSettingsListController : PSListController
@end

%hook PXSettingsListController
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    @autoreleasepool {
        id spec = nil;
        @try {
            if ([self respondsToSelector:@selector(specifierAtIndexPath:)])
                spec = [(id)self specifierAtIndexPath:ip];
        } @catch (NSException *e) { spec = nil; }

        if (!spec) {
            [(id)tv deselectRowAtIndexPath:ip animated:YES];
            return;
        }

        NSString *detail = [(id)spec propertyForKey:@"detail"];
        Class cls = detail ? NSClassFromString(detail) : Nil;
        if (cls) {
            PSViewController *vc = [[cls alloc] initForContentSize:[(id)self view].bounds.size];
            if (vc) {
                if ([vc respondsToSelector:@selector(setSpecifier:)])
                    [(id)vc performSelector:@selector(setSpecifier:) withObject:spec];
                if ([vc respondsToSelector:@selector(setParentController:)])
                    [(id)vc performSelector:@selector(setParentController:) withObject:self];
                [(id)self pushController:vc];
            }
        }
        [(id)tv deselectRowAtIndexPath:ip animated:NO];
    }
}
%end
