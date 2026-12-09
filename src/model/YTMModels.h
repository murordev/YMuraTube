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
    YTMShelfCarousel = 0,     // Горизонтальная лента карточек (квадратные/16:9/круглые)
    YTMShelfQuickPicks,       // 4 трека в столбце, горизонтальный скролл страницами
    YTMShelfList,             // Вертикальный список треков/результатов
    YTMShelfMoodGrid,         // Плитки настроений/жанров с цветной полоской слева
    YTMShelfNavButtons,       // Верхние кнопки Навигатора (Новинки, Чарты, Настроения)
    YTMShelfSpeedDial         // Кубики 3×3 (Speed Dial) со страницами и точками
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

@property (nonatomic, assign) BOOL isWideThumbnail;   // 16:9 (клип)
@property (nonatomic, assign) BOOL isCircleThumbnail; // Круг (артист)
@property (nonatomic, assign) BOOL isExplicit;
@property (nonatomic, assign) uint32_t stripeColor;   // ARGB для настроений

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
@property (nonatomic, strong) NSArray *items; // NSArray<YTMItem *>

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

@property (nonatomic, strong) NSArray *chips;   // NSArray<YTMChip *>
@property (nonatomic, strong) NSArray *shelves; // NSArray<YTMShelf *>
@property (nonatomic, copy) NSString *continuation;

@end
