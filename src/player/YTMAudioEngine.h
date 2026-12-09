#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

@class YTMItem;
@class YTMPage;

typedef enum {
    YTMRepeatOff = 0,
    YTMRepeatAll,
    YTMRepeatOne
} YTMRepeatMode;

extern NSString *const YTMAudioStateChangedNotification;
extern NSString *const YTMAudioProgressNotification;
extern NSString *const YTMAudioQueueChangedNotification;
extern NSString *const YTMAudioExtrasChangedNotification;
extern NSString *const YTMAudioHistoryChangedNotification;

@interface YTMAudioEngine : NSObject

+ (YTMAudioEngine *)shared;

@property (nonatomic, readonly) YTMItem *currentItem;
@property (nonatomic, readonly) NSArray *queue;          // NSArray<YTMItem *>
@property (nonatomic, readonly) NSInteger currentIndex;

@property (nonatomic, readonly) AVPlayer *player;
@property (nonatomic, readonly) BOOL isPlaying;
@property (nonatomic, readonly) BOOL isLoading;
@property (nonatomic, readonly) BOOL hasActiveTrack;
@property (nonatomic, readonly) NSTimeInterval currentTime;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) NSString *errorMessage;

@property (nonatomic, assign) BOOL videoMode;
@property (nonatomic, readonly) BOOL shuffleEnabled;
@property (nonatomic, readonly) YTMRepeatMode repeatMode;

/** Текст песни (`text`, `footer`) и похожие для текущего трека. */
@property (nonatomic, readonly) NSString *lyricsText;
@property (nonatomic, readonly) NSString *lyricsFooter;
@property (nonatomic, readonly) BOOL lyricsLoading;
@property (nonatomic, readonly) YTMPage *relatedPage;
@property (nonatomic, readonly) BOOL relatedLoading;

/** Состояние оценки текущего трека: @"like", @"dislike" или nil. */
@property (nonatomic, readonly) NSString *rating;
@property (nonatomic, readonly) NSString *likeCountText;
@property (nonatomic, readonly) NSString *dislikeCountText;
@property (nonatomic, readonly) NSString *queueTitle;

- (void)playItem:(YTMItem *)item;
- (void)playItems:(NSArray *)items atIndex:(NSInteger)index;
- (void)playPlaylist:(NSString *)playlistId browseId:(NSString *)browseId;

- (void)togglePlayPause;
- (void)play;
- (void)pause;
- (void)playNext;
- (void)playPrevious;
- (void)playAtIndex:(NSInteger)index;
- (void)seekTo:(NSTimeInterval)seconds;

- (void)toggleShuffle;
- (void)cycleRepeatMode;
- (void)rateCurrent:(NSString *)action;
- (void)stop;

- (void)loadLyricsIfNeeded;
- (void)loadRelatedIfNeeded;

/** Локальная история прослушанных треков (последние 50). */
+ (NSArray *)recentHistory;

@end
