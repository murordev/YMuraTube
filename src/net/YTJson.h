#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
@interface YTJson : NSObject
+ (NSDictionary *)parse:(NSData *)data;
+ (id)parseAny:(NSData *)data;
+ (NSData *)encode:(id)object;
+ (NSDictionary *)objectIn:(NSDictionary *)parent key:(NSString *)key;
+ (NSArray *)arrayIn:(NSDictionary *)parent key:(NSString *)key;
+ (NSDictionary *)objectAt:(NSArray *)array index:(NSUInteger)index;
+ (NSString *)textIn:(NSDictionary *)parent key:(NSString *)key;
+ (NSString *)stringIn:(NSDictionary *)parent key:(NSString *)key;
+ (NSString *)stringIn:(NSDictionary *)parent key:(NSString *)key
              fallback:(NSString *)fallback;
+ (NSInteger)intIn:(NSDictionary *)parent key:(NSString *)key;
+ (NSInteger)intIn:(NSDictionary *)parent key:(NSString *)key
          fallback:(NSInteger)fallback;
+ (double)doubleIn:(NSDictionary *)parent key:(NSString *)key
          fallback:(double)fallback;
+ (BOOL)boolIn:(NSDictionary *)parent key:(NSString *)key;
+ (BOOL)boolIn:(NSDictionary *)parent key:(NSString *)key fallback:(BOOL)fallback;
+ (NSString *)renderedText:(NSDictionary *)parent key:(NSString *)key;
+ (NSString *)renderedValue:(NSDictionary *)node;
+ (NSString *)thumbnailIn:(NSDictionary *)parent key:(NSString *)key minWidth:(CGFloat)width;
+ (NSDictionary *)findFirst:(NSString *)key in:(id)tree limit:(NSUInteger)limit;
+ (NSArray *)findAll:(NSString *)key in:(id)tree limit:(NSUInteger)limit;
+ (NSString *)findString:(NSString *)key in:(id)tree limit:(NSUInteger)limit;
+ (NSArray *)findAllOfAny:(NSArray *)keys in:(id)tree limit:(NSUInteger)limit;
@end
