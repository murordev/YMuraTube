#import <UIKit/UIKit.h>
@interface YTPlayerViewController : UIViewController
- (id)initWithVideoId:(NSString *)videoId title:(NSString *)title;
- (id)initWithVideoId:(NSString *)videoId
                title:(NSString *)title
             playlist:(NSString *)playlistId;
@end
