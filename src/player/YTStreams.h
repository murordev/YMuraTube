#import <Foundation/Foundation.h>
@class YTSabr;
extern NSString *const YTSabrLostNotification;
extern NSString *const YTSabrPinRefusedNotification;
@interface YTFormat : NSObject
@property (nonatomic, copy) NSString *url;
@property (nonatomic, assign) NSInteger width;
@property (nonatomic, assign) NSInteger height;
@property (nonatomic, copy) NSString *mimeType;
@property (nonatomic, assign) NSInteger itag;
@property (nonatomic, assign) NSInteger fps;
@property (nonatomic, copy) NSString *qualityLabel;
@property (nonatomic, assign) NSInteger bitrate;
@property (nonatomic, assign) NSInteger averageBitrate;
@property (nonatomic, assign) long long contentLength;
@property (nonatomic, copy) NSString *initialRangeStart;
@property (nonatomic, copy) NSString *initialRangeEnd;
@property (nonatomic, copy) NSString *indexRangeStart;
@property (nonatomic, copy) NSString *indexRangeEnd;
@property (nonatomic, assign) BOOL hasAudio;
@property (nonatomic, assign) BOOL hasVideo;
@property (nonatomic, copy) NSString *audioTrackId;
@property (nonatomic, copy) NSString *audioTrackName;
@property (nonatomic, assign) BOOL audioIsDefault;
@property (nonatomic, assign) BOOL audioIsOriginal;
@property (nonatomic, assign) BOOL audioIsCompressed;
@property (nonatomic, assign) BOOL audioIsAutoDubbed;
@property (nonatomic, copy) NSString *audioLanguage;
- (NSInteger)qualityTier;
- (BOOL)isH264;
@end
@interface YTStreams : NSObject
+ (NSArray *)formatsFrom:(NSDictionary *)playerResponse;
+ (NSArray *)rawFormatsIn:(NSDictionary *)playerResponse;
+ (NSString *)progressiveUrlIn:(NSDictionary *)playerResponse;
+ (NSString *)signatureNote:(NSString *)url;
+ (NSTimeInterval)lengthIn:(NSDictionary *)playerResponse;
+ (void)probeSabr:(NSDictionary *)playerResponse;
+ (void)setNextSabrLiveStart:(NSTimeInterval)seconds;
+ (void)setNextSabrLiveFrom:(YTSabr *)sabr;
+ (YTSabr *)sabrFor:(NSDictionary *)playerResponse
          maxHeight:(NSInteger)maxHeight
         audioTrack:(NSString *)trackId;
+ (YTSabr *)sabrFor:(NSDictionary *)playerResponse
          maxHeight:(NSInteger)maxHeight
         audioTrack:(NSString *)trackId
              exact:(BOOL)exact;
+ (BOOL)renewSabr:(YTSabr *)sabr;
+ (YTSabr *)detachedSabrFor:(NSDictionary *)playerResponse
                  maxHeight:(NSInteger)maxHeight;
+ (YTSabr *)detachedSabrFor:(NSDictionary *)playerResponse
                  maxHeight:(NSInteger)maxHeight
                 audioTrack:(NSString *)trackId;
+ (NSArray *)sabrHeights;
+ (NSArray *)heightsInResponse:(NSDictionary *)playerResponse;
+ (NSInteger)sabrPlayingHeight;
+ (YTSabr *)lastSabr;
+ (NSArray *)sabrAudioTracks;
+ (NSArray *)audioTracksIn:(NSArray *)formats;
+ (NSString *)trackIdForMode:(NSInteger)mode in:(NSArray *)rawFormats;
+ (NSString *)trackIdForMode:(NSInteger)mode inFormats:(NSArray *)formats;
+ (NSArray *)heightsIn:(NSArray *)formats;
+ (YTFormat *)chooseVideo:(NSArray *)formats maxHeight:(NSInteger)maxHeight;
+ (YTFormat *)chooseAudio:(NSArray *)formats preferredTrack:(NSString *)trackId;
+ (NSInteger)deviceMaxHeight;
+ (BOOL)prefersThirtyFrames;
+ (NSInteger)framesForHeight:(NSInteger)height;
+ (NSInteger)framesForItag:(NSInteger)itag;
+ (NSArray *)sixtyOnlyHeights;
+ (BOOL)deviceDislikesSixtyFrames;
+ (BOOL)isBeyondDevice:(NSInteger)height;
@end
