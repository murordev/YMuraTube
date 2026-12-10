#import <Foundation/Foundation.h>
extern NSString *const YTDownloadsChangedNotification;
@interface YTDownloadItem : NSObject
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *channelTitle;
@property (nonatomic, copy) NSString *published;
@property (nonatomic, copy) NSString *viewCount;
@property (nonatomic, copy) NSString *duration;
@property (nonatomic, copy) NSString *thumbnailUrl;
@property (nonatomic, assign) long long gotBytes;
@property (nonatomic, assign) long long totalBytes;
@property (nonatomic, assign) NSInteger height;
@property (nonatomic, copy) NSString *audioTrack;
@property (nonatomic, assign) BOOL complete;
@property (nonatomic, assign) BOOL muxing;
@property (nonatomic, assign) NSTimeInterval addedAt;
- (float)progress;
- (NSString *)filePath;
- (NSString *)thumbnailPath;
@end
@interface YTDownloads : NSObject
+ (NSArray *)items;
+ (NSArray *)videos;
+ (long long)bytesFor:(NSString *)videoId;
+ (YTDownloadItem *)itemFor:(NSString *)videoId height:(NSInteger)height;
+ (NSArray *)itemsFor:(NSString *)videoId;
+ (BOOL)haveAny:(NSString *)videoId;
+ (BOOL)isBusy:(NSString *)videoId height:(NSInteger)height;
+ (BOOL)isBusyAny:(NSString *)videoId;
+ (void)start:(NSString *)videoId
        title:(NSString *)title
      details:(NSDictionary *)details
         item:(id)videoItem
       height:(NSInteger)height;
+ (void)start:(NSString *)videoId
        title:(NSString *)title
      details:(NSDictionary *)details
         item:(id)videoItem
       height:(NSInteger)height
   audioTrack:(NSString *)trackId;
+ (void)askTracksFor:(NSString *)videoId
                done:(void (^)(NSArray *tracks))done;
+ (NSArray *)offeredHeights;
+ (void)askHeightsFor:(NSString *)videoId
                 done:(void (^)(NSArray *heights))done;
+ (NSString *)titleForHeight:(NSInteger)height;
+ (void)stop:(NSString *)videoId height:(NSInteger)height;
+ (void)remove:(NSString *)videoId height:(NSInteger)height;
+ (BOOL)looksWhole:(NSString *)path;
+ (NSString *)sizeText:(long long)bytes;
+ (void)keepThumbnail:(NSString *)videoId url:(NSString *)url;
@end
