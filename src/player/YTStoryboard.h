#import <UIKit/UIKit.h>
@interface YTStoryboardFrame : NSObject
@property (nonatomic, copy) NSString *sheet;
@property (nonatomic, assign) NSInteger column;
@property (nonatomic, assign) NSInteger row;
@property (nonatomic, assign) NSInteger width;
@property (nonatomic, assign) NSInteger height;
@end
@interface YTStoryboard : NSObject
+ (YTStoryboard *)parse:(NSString *)spec;
+ (NSString *)specIn:(NSDictionary *)playerResponse;
- (YTStoryboardFrame *)frameAt:(NSTimeInterval)seconds;
@end
