#import <Foundation/Foundation.h>

@class YTMPage;

@interface YTMusicApi : NSObject

/** Выполняет внутренний POST-запрос к music.youtube.com/youtubei/v1/<endpoint> */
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

/**
 * Очередь треков + вкладки «Текст» и «Похожие» из `next`.
 * Ключи: `items` (NSArray<YTMItem *>), `currentIndex` (NSNumber),
 * `title`, `lyricsBrowseId`, `relatedBrowseId`, `automixPlaylistId`.
 */
+ (NSDictionary *)queueForVideo:(NSString *)videoId playlist:(NSString *)playlistId;

/** Текст песни (`text`, `footer`) по `browseId` вида `MPLYt_…`. */
+ (NSDictionary *)lyricsForBrowseId:(NSString *)browseId;

/** Похожие треки/альбомы по `browseId` вида `MPTRt_…`. */
+ (YTMPage *)relatedForBrowseId:(NSString *)browseId;

/**
 * Достаёт локальный или прямой URL воспроизведения через YTApi + YTStreams + YTHlsProxy.
 * `maxHeight` — 144 для аудио-режима (минимальный трафик) или 360/720/1080 для видео.
 */
+ (NSString *)resolveStreamForVideo:(NSString *)videoId
                          maxHeight:(NSInteger)maxHeight
                     playerResponse:(NSDictionary **)outResponse
                            botGate:(BOOL *)outBotGate;

+ (BOOL)rateTrack:(NSString *)videoId as:(NSString *)action;

@end
