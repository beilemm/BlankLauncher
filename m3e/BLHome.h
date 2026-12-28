#import <UIKit/UIKit.h>
#import "BLBridge.h"

@interface BLHomeViewController : UIViewController <BLBackend>
- (NSString *)imageName;
@end

// Puts the home screen in the detail column at launch.
void BLShowHome(UIWindow *window);
