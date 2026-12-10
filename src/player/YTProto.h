#import <Foundation/Foundation.h>
#pragma mark Сборка
@interface YTProtoWriter : NSObject
+ (YTProtoWriter *)writer;
- (void)putVarint:(uint64_t)value field:(NSUInteger)field;
- (void)putBool:(BOOL)value field:(NSUInteger)field;
- (void)putData:(NSData *)value field:(NSUInteger)field;
- (void)putString:(NSString *)value field:(NSUInteger)field;
- (void)putFloat:(float)value field:(NSUInteger)field;
- (void)putMessage:(YTProtoWriter *)value field:(NSUInteger)field;
- (NSData *)data;
@end
#pragma mark Разбор
@interface YTProtoReader : NSObject
+ (YTProtoReader *)readerWithData:(NSData *)data;
- (BOOL)next;
- (NSUInteger)field;
- (uint64_t)takeVarint;
- (NSData *)takeData;
- (NSString *)takeString;
@end
