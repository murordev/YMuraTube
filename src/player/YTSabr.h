#import <Foundation/Foundation.h>
@class YTHttpResponse;
@interface YTSabrFormat : NSObject
@property (nonatomic, assign) NSInteger itag;
@property (nonatomic, assign) uint64_t lastModified;
@property (nonatomic, strong) NSString *xtags;
@property (nonatomic, assign) NSInteger height;
+ (YTSabrFormat *)formatWithItag:(NSInteger)itag lastModified:(uint64_t)lastModified;
@end
@interface YTSabr : NSObject
+ (NSData *)dataFromBase64Url:(NSString *)text;
- (id)initWithUrl:(NSString *)abrUrl
           config:(NSData *)config
          videoId:(NSString *)videoId
          poToken:(NSString *)poToken;
- (BOOL)requestVideo:(YTSabrFormat *)video
               audio:(YTSabrFormat *)audio
             fromMs:(int64_t)startMs;
- (void)setAvailableVideo:(NSArray *)video audio:(NSArray *)audio;
- (BOOL)requestMoreFrom:(NSTimeInterval)playerTime;
- (NSData *)videoInit;
- (NSData *)audioInit;
- (NSInteger)videoInitItag;
- (NSData *)videoInitForItag:(NSInteger)itag;
- (NSInteger)videoSegmentItag:(NSInteger)sequence;
- (NSData *)videoSegment:(NSInteger)sequence;
- (NSData *)audioSegment:(NSInteger)sequence;
@property (nonatomic, assign) BOOL liveMode;
@property (nonatomic, assign) BOOL portraitFrame;
@property (nonatomic, readonly) NSTimeInterval liveStartSeconds;
@property (nonatomic, readonly) NSTimeInterval liveHeadSeconds;
@property (nonatomic, readonly) int64_t liveHeadSequence;
- (NSTimeInterval)liveLimitSeconds;
- (BOOL)liveServerRefusing;
- (NSUInteger)received;
- (void)setLiveStartHint:(NSTimeInterval)seconds;
- (void)adoptLiveProgressFrom:(YTSabr *)other;
- (NSTimeInterval)liveFilledSeconds;
- (NSTimeInterval)liveLimitSeenAgo;
- (NSTimeInterval)typicalLiveSpan;
- (NSTimeInterval)liveNextTime;
- (BOOL)restartSession;
+ (void)rememberLiveHead:(NSTimeInterval)seconds forVideo:(NSString *)videoId;
+ (NSTimeInterval)rememberedLiveHeadForVideo:(NSString *)videoId;
- (NSMutableURLRequest *)prepareRequestFrom:(NSTimeInterval)playerTime;
- (YTHttpResponse *)perform:(NSMutableURLRequest *)request;
- (BOOL)absorb:(YTHttpResponse *)response;
- (NSUInteger)delivered;
- (NSTimeInterval)videoSegmentStart:(NSInteger)sequence;
- (NSTimeInterval)videoSegmentDuration:(NSInteger)sequence;
- (NSTimeInterval)audioSegmentStart:(NSInteger)sequence;
- (NSTimeInterval)audioSegmentDuration:(NSInteger)sequence;
- (NSArray *)audioSequences;
- (NSArray *)videoSequences;
- (NSTimeInterval)backoff;
- (int64_t)backoffMs;
- (NSTimeInterval)startForSequence:(NSInteger)sequence average:(NSTimeInterval)average;
- (void)rewindTo:(NSTimeInterval)seconds;
- (void)forgetBefore:(NSTimeInterval)seconds;
- (NSString *)reloadToken;
- (BOOL)needsReload;
- (NSString *)videoId;
- (NSInteger)playingItag;
- (NSInteger)deliveredVideoItag;
- (NSInteger)audioItag;
- (NSInteger)requests;
- (void)setWantedHeight:(NSInteger)height;
- (void)pinVideo:(YTSabrFormat *)format hard:(BOOL)hard;
- (NSInteger)pinnedVideoItag;
- (BOOL)takeVideoTrackChanged;
- (BOOL)stepDownVideo;
- (void)adoptUrl:(NSString *)abrUrl config:(NSData *)config;
- (NSTimeInterval)bufferedSeconds;
- (NSInteger)videoSegmentCount;
- (NSString *)storageNote;
- (NSTimeInterval)duration;
@end
