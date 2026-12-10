#import <Foundation/Foundation.h>
#pragma mark Описание дорожки
@interface YTTrackInit : NSObject
@property (nonatomic, assign) uint32_t timescale;
@property (nonatomic, assign) uint32_t trackId;
#pragma mark Видео
@property (nonatomic, strong) NSArray *sps;
@property (nonatomic, strong) NSArray *pps;
@property (nonatomic, assign) uint8_t nalLengthSize;
@property (nonatomic, assign) uint32_t width;
@property (nonatomic, assign) uint32_t height;
#pragma mark Звук
@property (nonatomic, assign) uint8_t audioObjectType;
@property (nonatomic, assign) uint8_t samplingFrequencyIndex;
@property (nonatomic, assign) uint8_t channelConfig;
@property (nonatomic, readonly) BOOL isVideo;
@end
#pragma mark Сэмпл
@interface YTSample : NSObject
@property (nonatomic, assign) uint32_t offset;
@property (nonatomic, assign) uint32_t size;
@property (nonatomic, assign) uint32_t duration;
@property (nonatomic, assign) int32_t compositionOffset;
@property (nonatomic, assign) BOOL isSync;
@end
#pragma mark Фрагмент
@interface YTFragment : NSObject
@property (nonatomic, assign) uint64_t baseMediaDecodeTime;
@property (nonatomic, assign) uint32_t dataOffset;
@property (nonatomic, strong) NSArray *samples;
@end
#pragma mark Запись карты фрагментов
@interface YTSidxEntry : NSObject
@property (nonatomic, assign) uint64_t offset;
@property (nonatomic, assign) uint32_t size;
@property (nonatomic, assign) uint32_t duration;
@end
@interface YTMp4 : NSObject
+ (YTTrackInit *)parseInit:(NSData *)data;
+ (NSArray *)parseSidx:(NSData *)data
           firstOffset:(uint64_t)firstOffset
             timescale:(uint32_t *)timescale;
+ (YTFragment *)parseFragment:(NSData *)data init:(YTTrackInit *)init;
@end
