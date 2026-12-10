#import <Foundation/Foundation.h>
@class YTTrackInit;
@interface YTTsMuxer : NSObject
- (id)initWithVideo:(YTTrackInit *)videoInit audio:(YTTrackInit *)audioInit;
- (void)addVideoSample:(NSData *)sample
                   pts:(uint64_t)pts
                   dts:(uint64_t)dts
                keyframe:(BOOL)keyframe;
- (void)addAudioSample:(NSData *)sample pts:(uint64_t)pts;
- (NSData *)finish;
@end
