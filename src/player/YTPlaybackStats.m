#import "YTPlaybackStats.h"
static unsigned long long _bytes = 0;
static double _kbps = 0;
@implementation YTPlaybackStats
+ (void)noteTransfer:(NSUInteger)bytes elapsed:(NSTimeInterval)seconds {
    [self noteTransfer:bytes elapsed:seconds paced:NO];
}
+ (void)noteTransfer:(NSUInteger)bytes
             elapsed:(NSTimeInterval)seconds
               paced:(BOOL)paced {
    if (bytes == 0) {
        return;
    }
    @synchronized (self) {
        _bytes += bytes;
        if (bytes < 16 * 1024 || seconds <= 0.01) {
            return;
        }
        double sample = bytes * 8.0 / seconds / 1000.0;
        if (_kbps <= 0) {
            _kbps = sample;
            return;
        }
        if (paced) {
            _kbps = (sample > _kbps) ? sample : _kbps * 0.95 + sample * 0.05;
            return;
        }
        _kbps = _kbps * 0.7 + sample * 0.3;
    }
}
+ (unsigned long long)totalBytes {
    @synchronized (self) {
        return _bytes;
    }
}
+ (double)speedKbps {
    @synchronized (self) {
        return _kbps;
    }
}
@end
