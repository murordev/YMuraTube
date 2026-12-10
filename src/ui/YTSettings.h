#import <Foundation/Foundation.h>
extern NSString *const YTSettingsChangedNotification;
typedef enum {
    YTDeliverySabr = 0,
    YTDeliveryAndroidVr = 1
} YTDelivery;
typedef enum {
    YTAudioLanguageOriginal = 0,
    YTAudioLanguageDeviceAuthored = 1,
    YTAudioLanguageDeviceAny = 2,
    YTAudioLanguageAsk = 3
} YTAudioLanguage;
@interface YTSettings : NSObject
#pragma mark Язык
+ (NSString *)interfaceLanguage;
+ (void)setInterfaceLanguage:(NSString *)code;
+ (NSString *)language;
+ (void)setLanguage:(NSString *)language;
+ (NSArray *)languageOptions;
+ (NSString *)languageTitle:(NSString *)code;
#pragma mark Видео
+ (NSInteger)preferredHeight;
+ (void)setPreferredHeight:(NSInteger)height;
+ (NSInteger)shortsHeight;
+ (void)setShortsHeight:(NSInteger)height;
+ (NSArray *)qualityOptions;
+ (NSString *)qualityTitle:(NSInteger)height;
#pragma mark Превью
+ (NSInteger)thumbnailWidth;
+ (void)setThumbnailWidth:(NSInteger)width;
+ (NSArray *)thumbnailOptions;
+ (NSString *)thumbnailTitle:(NSInteger)width;
#pragma mark Поток
+ (YTDelivery)delivery;
+ (void)setDelivery:(YTDelivery)delivery;
+ (NSArray *)deliveryOptions;
+ (NSString *)deliveryTitle:(YTDelivery)delivery;
+ (NSString *)deliveryHint:(YTDelivery)delivery;
#pragma mark Языковая дорожка
+ (YTAudioLanguage)downloadAudioLanguage;
+ (void)setDownloadAudioLanguage:(YTAudioLanguage)mode;
+ (YTAudioLanguage)playbackAudioLanguage;
+ (void)setPlaybackAudioLanguage:(YTAudioLanguage)mode;
+ (NSArray *)audioLanguageOptions;
+ (NSString *)audioLanguageTitle:(YTAudioLanguage)mode;
+ (NSString *)audioLanguageHint:(YTAudioLanguage)mode;
#pragma mark Переключатели
+ (BOOL)showsChannelIcons;
+ (void)setShowsChannelIcons:(BOOL)shows;
+ (BOOL)usesAlternateIcon;
+ (void)setUsesAlternateIcon:(BOOL)uses;
+ (BOOL)autoFullscreenInLandscape;
+ (void)setAutoFullscreenInLandscape:(BOOL)automatic;
+ (BOOL)autoplayNextInQueue;
+ (void)setAutoplayNextInQueue:(BOOL)automatic;
+ (double)subtitleOffset;
+ (void)setSubtitleOffset:(double)seconds;
+ (double)subtitlePlace;
+ (void)setSubtitlePlace:(double)share;
+ (double)subtitlePlaceX;
+ (void)setSubtitlePlaceX:(double)share;
+ (BOOL)autoplayNextShort;
+ (void)setAutoplayNextShort:(BOOL)automatic;
+ (BOOL)hidesShorts;
+ (void)setHidesShorts:(BOOL)hides;
+ (BOOL)showsDislikes;
+ (void)setShowsDislikes:(BOOL)shows;
+ (BOOL)allowsSixtyFrames;
+ (void)setAllowsSixtyFrames:(BOOL)allows;
+ (BOOL)prefersThirtyByDevice;
@end
