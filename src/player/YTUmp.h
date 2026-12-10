#import <Foundation/Foundation.h>
typedef enum {
    YTUmpLiveHead = 31,
    YTUmpResumePoint = 69,
    YTUmpMediaHeader = 20,
    YTUmpMedia = 21,
    YTUmpMediaEnd = 22,
    YTUmpNextRequestPolicy = 35,
    YTUmpFormatInitialization = 42,
    YTUmpRedirect = 43,
    YTUmpError = 44,
    YTUmpProtectionStatus = 58,
    YTUmpReload = 46,
    YTUmpStartPolicy = 47,
    YTUmpRequestId = 52,
    YTUmpCancelPolicy = 53
} YTUmpPartId;
@interface YTUmpPart : NSObject
@property (nonatomic, assign) NSUInteger type;
@property (nonatomic, strong) NSData *body;
@property (nonatomic, assign) NSUInteger size;
@property (nonatomic, assign) NSUInteger headerId;
@property (nonatomic, strong) NSData *media;
@end
@interface YTUmp : NSObject
+ (void)read:(NSData *)data
   remainder:(NSUInteger *)remainder
     handler:(void (^)(YTUmpPart *part))handler;
@end
@interface YTUmpCollector : NSObject
- (void)reset;
- (void)feed:(NSData *)chunk;
- (NSArray *)finish;
- (unsigned long long)bytes;
- (NSUInteger)tail;
@end
