#import <Foundation/Foundation.h>
@class YTMPage;
@interface YTMusicApi : NSObject
+ (NSDictionary *)post:(NSString *)endpoint
                  body:(NSDictionary *)body
           queryString:(NSString *)qs
                   ttl:(NSTimeInterval)ttl;
+ (NSString *)bestThumb:(NSDictionary *)container;
+ (YTMPage *)homeWithParams:(NSString *)params;
+ (YTMPage *)homeContinuation:(NSString *)continuation;
+ (YTMPage *)explore;
+ (YTMPage *)browse:(NSString *)browseId params:(NSString *)params;
+ (YTMPage *)libraryLanding;
+ (YTMPage *)search:(NSString *)query params:(NSString *)params;
+ (NSArray *)searchSuggestions:(NSString *)query;
+ (NSDictionary *)queueForVideo:(NSString *)videoId playlist:(NSString *)playlistId;
+ (NSDictionary *)lyricsForBrowseId:(NSString *)browseId;
+ (YTMPage *)relatedForBrowseId:(NSString *)browseId;
+ (NSString *)resolveStreamForVideo:(NSString *)videoId
                          maxHeight:(NSInteger)maxHeight
                     playerResponse:(NSDictionary **)outResponse
                            botGate:(BOOL *)outBotGate;
+ (BOOL)rateTrack:(NSString *)videoId as:(NSString *)action;
@end
