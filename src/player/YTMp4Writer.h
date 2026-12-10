#import <Foundation/Foundation.h>
@interface YTMp4Writer : NSObject
+ (BOOL)writeTo:(NSString *)path
      videoPath:(NSString *)videoPath
      audioPath:(NSString *)audioPath
       progress:(BOOL (^)(float part))progress;
@end
