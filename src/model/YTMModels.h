#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
typedef enum {
    YTMItemSong = 0,
    YTMItemVideo,
    YTMItemAlbum,
    YTMItemPlaylist,
    YTMItemArtist,
    YTMItemMood
} YTMItemKind;
typedef enum {
    YTMShelfCarousel = 0,     
    YTMShelfQuickPicks,       
    YTMShelfList,             
    YTMShelfMoodGrid,         
    YTMShelfNavButtons,       
    YTMShelfSpeedDial         
} YTMShelfStyle;
@interface YTMItem : NSObject
@property (nonatomic, assign) YTMItemKind kind;
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *playlistId;
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *params;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *artistName;
@property (nonatomic, copy) NSString *artistBrowseId;
@property (nonatomic, copy) NSString *albumName;
@property (nonatomic, copy) NSString *albumBrowseId;
@property (nonatomic, copy) NSString *duration;
@property (nonatomic, copy) NSString *thumbnail;
@property (nonatomic, assign) BOOL isWideThumbnail;   
@property (nonatomic, assign) BOOL isCircleThumbnail; 
@property (nonatomic, assign) BOOL isExplicit;
@property (nonatomic, assign) uint32_t stripeColor;   
- (BOOL)isPlayable;
- (NSString *)displaySubtitle;
+ (YTMItem *)fromTwoRowRenderer:(NSDictionary *)renderer;
+ (YTMItem *)fromResponsiveListItem:(NSDictionary *)renderer;
+ (YTMItem *)fromNavigationButton:(NSDictionary *)renderer;
+ (YTMItem *)fromPlaylistPanelVideo:(NSDictionary *)renderer;
@end
@interface YTMChip : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *params;
@property (nonatomic, assign) BOOL selected;
@end
@interface YTMShelf : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *strapline;
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *params;
@property (nonatomic, copy) NSString *moreTitle;
@property (nonatomic, assign) YTMShelfStyle style;
@property (nonatomic, strong) NSArray *items; 
@end
@interface YTMPage : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *secondSubtitle;
@property (nonatomic, copy) NSString *pageDescription;
@property (nonatomic, copy) NSString *headerImageUrl;
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *playAllVideoId;
@property (nonatomic, copy) NSString *playAllPlaylistId;
@property (nonatomic, assign) BOOL isArtistHeader;
@property (nonatomic, strong) NSArray *chips;   
@property (nonatomic, strong) NSArray *shelves; 
@property (nonatomic, copy) NSString *continuation;
@end
