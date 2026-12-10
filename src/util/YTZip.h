#import <Foundation/Foundation.h>
@interface YTZip : NSObject
+ (NSArray *)namesInArchive:(NSString *)path;
+ (NSData *)dataForEntry:(NSString *)name inArchive:(NSString *)path;
@end
