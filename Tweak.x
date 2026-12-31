#import <UIKit/UIKit.h>
#import "Menu.h"

%ctor {
    @autoreleasepool {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{
            [FFAeroMenu start];
        });
    }
}
