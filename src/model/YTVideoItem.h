#import <Foundation/Foundation.h>
NSString *YTTileLineText(NSDictionary *line, NSInteger index);
@interface YTVideoItem : NSObject
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *playlistId;
- (BOOL)isPlaylist;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *channelTitle;
@property (nonatomic, copy) NSString *channelId;
@property (nonatomic, copy) NSString *channelThumbnail;
@property (nonatomic, copy) NSString *thumbnail;
@property (nonatomic, copy) NSString *duration;
@property (nonatomic, copy) NSString *viewCount;
@property (nonatomic, copy) NSString *published;
@property (nonatomic, assign) BOOL isLive;
@property (nonatomic, assign) double watchedShare;
@property (nonatomic, assign) NSTimeInterval resumeAt;
@property (nonatomic, assign) BOOL isShort;
@property (nonatomic, copy) NSString *shortsSequence;
- (NSString *)metadataLine;
+ (YTVideoItem *)fromRenderer:(NSDictionary *)renderer;
+ (NSArray *)parseFrom:(id)tree;
+ (NSArray *)parseShortsFrom:(id)tree;
+ (NSArray *)parseChannelsFrom:(id)tree;
@end
