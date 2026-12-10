#import <Foundation/Foundation.h>
#import <Security/Security.h>
BOOL YTServerTrustIsValid(SecTrustRef trust, NSString *host);
NSMutableURLRequest *YTRequest(NSString *url,
                               NSURLRequestCachePolicy policy,
                               NSTimeInterval timeout);
Class YTNetworkClass(NSString *name);
NSString *YTEncodeParameter(NSString *value);
@interface YTHttpResponse : NSObject
@property (nonatomic, assign) NSInteger statusCode;
@property (nonatomic, strong) NSData *body;
@property (nonatomic, strong) NSDictionary *headers;
@property (nonatomic, strong) NSError *error;
@property (nonatomic, assign) long long expectedLength;
@property (nonatomic, assign) NSTimeInterval headersAt;
@property (nonatomic, readonly) BOOL isSuccessful;
@property (nonatomic, strong) id streamed;
@property (nonatomic, readonly) NSString *text;
@end
@interface YTHttp : NSObject
+ (YTHttpResponse *)send:(NSURLRequest *)request bodyLimit:(NSUInteger)bodyLimit;
+ (YTHttpResponse *)send:(NSURLRequest *)request
               bodyLimit:(NSUInteger)bodyLimit
                 caching:(BOOL)caching;
+ (NSInteger)trustChecks;
+ (NSTimeInterval)trustSeconds;
+ (YTHttpResponse *)stream:(NSURLRequest *)request
                 onHeaders:(void (^)(YTHttpResponse *head))onHeaders
                   onChunk:(BOOL (^)(NSData *chunk))onChunk;
+ (YTHttpResponse *)stream:(NSURLRequest *)request
                 idleLimit:(NSTimeInterval)idleLimit
                 onHeaders:(void (^)(YTHttpResponse *head))onHeaders
                   onChunk:(BOOL (^)(NSData *chunk))onChunk;
+ (YTHttpResponse *)send:(NSURLRequest *)request
               bodyLimit:(NSUInteger)bodyLimit
             cacheForTTL:(NSTimeInterval)ttl;
+ (void)dropMemoryCache;
@end
