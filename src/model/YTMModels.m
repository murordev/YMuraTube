#import "YTMModels.h"
#import "YTJson.h"
#import "YTText.h"

static NSString *YTMRunsText(NSDictionary *dict) {
    if (![dict isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSString *simple = [YTJson textIn:dict key:@"simpleText"];
    if ([simple length] > 0) {
        return YTSafeText(simple);
    }

    NSArray *runs = [YTJson arrayIn:dict key:@"runs"];
    if ([runs count] == 0) {
        return nil;
    }

    NSMutableString *out = [NSMutableString string];
    for (NSDictionary *run in runs) {
        NSString *t = [YTJson textIn:run key:@"text"];
        if ([t length] > 0) {
            [out appendString:t];
        }
    }

    return [out length] > 0 ? YTSafeText(out) : nil;
}

static NSString *YTMBestThumbnail(NSDictionary *thumbnailContainer) {
    NSArray *thumbs = [YTJson arrayIn:thumbnailContainer key:@"thumbnails"];
    if ([thumbs count] == 0) {
        return nil;
    }

    // Берём самую крупную — YTImageLoader сам подставит размер под место показа.
    NSDictionary *last = [thumbs lastObject];
    return [YTJson textIn:last key:@"url"];
}

@implementation YTMItem

- (BOOL)isPlayable {
    return [self.videoId length] > 0;
}

- (NSString *)displaySubtitle {
    if ([self.subtitle length] > 0) {
        return self.subtitle;
    }
    if ([self.artistName length] > 0 && [self.duration length] > 0) {
        return [NSString stringWithFormat:@"%@ • %@", self.artistName, self.duration];
    }
    if ([self.artistName length] > 0) {
        return self.artistName;
    }
    return self.duration ?: @"";
}

+ (YTMItemKind)kindForPageType:(NSString *)pageType hasVideo:(BOOL)hasVideo {
    if ([pageType isEqualToString:@"MUSIC_PAGE_TYPE_ALBUM"]) {
        return YTMItemAlbum;
    }
    if ([pageType isEqualToString:@"MUSIC_PAGE_TYPE_PLAYLIST"]) {
        return YTMItemPlaylist;
    }
    if ([pageType isEqualToString:@"MUSIC_PAGE_TYPE_ARTIST"]) {
        return YTMItemArtist;
    }
    if ([pageType isEqualToString:@"MUSIC_PAGE_TYPE_USER_CHANNEL"]) {
        return YTMItemArtist;
    }
    if (hasVideo) {
        return YTMItemSong;
    }
    return YTMItemPlaylist;
}

+ (YTMItem *)fromTwoRowRenderer:(NSDictionary *)r {
    if (![r isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    YTMItem *item = [[YTMItem alloc] init];
    item.title = YTMRunsText([YTJson objectIn:r key:@"title"]);
    item.subtitle = YTMRunsText([YTJson objectIn:r key:@"subtitle"]);

    NSDictionary *thumbRenderer = [YTJson objectIn:[YTJson objectIn:r key:@"thumbnailRenderer"]
                                               key:@"musicThumbnailRenderer"];
    item.thumbnail = YTMBestThumbnail([YTJson objectIn:thumbRenderer key:@"thumbnail"]);

    NSString *aspect = [YTJson textIn:r key:@"aspectRatio"];
    item.isWideThumbnail = [aspect rangeOfString:@"RECTANGLE_16_9"].location != NSNotFound;

    NSString *crop = [YTJson textIn:thumbRenderer key:@"thumbnailCrop"];
    item.isCircleThumbnail = [crop rangeOfString:@"CIRCLE"].location != NSNotFound;

    NSDictionary *nav = [YTJson objectIn:r key:@"navigationEndpoint"];
    if (nav == nil) {
        NSDictionary *overlay = [YTJson objectIn:r key:@"thumbnailOverlay"];
        NSDictionary *btn = [YTJson findFirst:@"musicPlayButtonRenderer" in:overlay limit:100];
        nav = [YTJson objectIn:btn key:@"playNavigationEndpoint"];
    }

    NSDictionary *watch = [YTJson objectIn:nav key:@"watchEndpoint"];
    NSDictionary *watchPlaylist = [YTJson objectIn:nav key:@"watchPlaylistEndpoint"];
    NSDictionary *browse = [YTJson objectIn:nav key:@"browseEndpoint"];

    if (watch != nil) {
        item.videoId = [YTJson textIn:watch key:@"videoId"];
        item.playlistId = [YTJson textIn:watch key:@"playlistId"];
        item.kind = item.isWideThumbnail ? YTMItemVideo : YTMItemSong;
    } else if (watchPlaylist != nil) {
        item.playlistId = [YTJson textIn:watchPlaylist key:@"playlistId"];
        item.kind = YTMItemPlaylist;
    } else if (browse != nil) {
        item.browseId = [YTJson textIn:browse key:@"browseId"];
        item.params = [YTJson textIn:browse key:@"params"];

        NSDictionary *cfg = [YTJson objectIn:[YTJson objectIn:browse
            key:@"browseEndpointContextSupportedConfigs"]
            key:@"browseEndpointContextMusicConfig"];
        NSString *pageType = [YTJson textIn:cfg key:@"pageType"];
        item.kind = [self kindForPageType:pageType hasVideo:NO];
        if (item.kind == YTMItemArtist) {
            item.isCircleThumbnail = YES;
        }
    }

    // Если у карточки альбома/плейлиста есть кнопка быстрого запуска playNavigationEndpoint,
    // запомним её playlistId, чтобы можно было запускать сразу.
    if ([item.playlistId length] == 0) {
        NSDictionary *overlay = [YTJson objectIn:r key:@"thumbnailOverlay"];
        NSDictionary *btn = [YTJson findFirst:@"musicPlayButtonRenderer" in:overlay limit:100];
        NSDictionary *playNav = [YTJson objectIn:btn key:@"playNavigationEndpoint"];
        NSDictionary *wp = [YTJson objectIn:playNav key:@"watchPlaylistEndpoint"];
        if (wp != nil) {
            item.playlistId = [YTJson textIn:wp key:@"playlistId"];
        }
        NSDictionary *we = [YTJson objectIn:playNav key:@"watchEndpoint"];
        if (we != nil && [item.playlistId length] == 0) {
            item.playlistId = [YTJson textIn:we key:@"playlistId"];
        }
    }

    if ([item.title length] == 0 && [item.videoId length] == 0 &&
        [item.browseId length] == 0 && [item.playlistId length] == 0) {
        return nil;
    }

    return item;
}

+ (YTMItem *)fromResponsiveListItem:(NSDictionary *)r {
    if (![r isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    YTMItem *item = [[YTMItem alloc] init];

    NSDictionary *thumbRenderer = [YTJson objectIn:[YTJson objectIn:r key:@"thumbnail"]
                                               key:@"musicThumbnailRenderer"];
    item.thumbnail = YTMBestThumbnail([YTJson objectIn:thumbRenderer key:@"thumbnail"]);

    NSString *crop = [YTJson textIn:thumbRenderer key:@"thumbnailCrop"];
    item.isCircleThumbnail = [crop rangeOfString:@"CIRCLE"].location != NSNotFound;

    // 1. Endpoint воспроизведения из оверлея (приоритетно для треков)
    NSDictionary *overlay = [YTJson objectIn:r key:@"overlay"];
    NSDictionary *playBtn = [YTJson findFirst:@"musicPlayButtonRenderer" in:overlay limit:120];
    NSDictionary *playNav = [YTJson objectIn:playBtn key:@"playNavigationEndpoint"];
    NSDictionary *watch = [YTJson objectIn:playNav key:@"watchEndpoint"];
    NSDictionary *watchPl = [YTJson objectIn:playNav key:@"watchPlaylistEndpoint"];

    if (watch != nil) {
        item.videoId = [YTJson textIn:watch key:@"videoId"];
        item.playlistId = [YTJson textIn:watch key:@"playlistId"];
    } else if (watchPl != nil) {
        item.playlistId = [YTJson textIn:watchPl key:@"playlistId"];
    }

    // 2. Корневой navigationEndpoint (часто у альбомов, плейлистов, артистов в поиске)
    NSDictionary *rootNav = [YTJson objectIn:r key:@"navigationEndpoint"];
    NSDictionary *rootBrowse = [YTJson objectIn:rootNav key:@"browseEndpoint"];
    if (rootBrowse != nil) {
        item.browseId = [YTJson textIn:rootBrowse key:@"browseId"];
        item.params = [YTJson textIn:rootBrowse key:@"params"];
        NSDictionary *cfg = [YTJson objectIn:[YTJson objectIn:rootBrowse
            key:@"browseEndpointContextSupportedConfigs"]
            key:@"browseEndpointContextMusicConfig"];
        NSString *pageType = [YTJson textIn:cfg key:@"pageType"];
        item.kind = [self kindForPageType:pageType hasVideo:([item.videoId length] > 0)];
        if (item.kind == YTMItemArtist) {
            item.isCircleThumbnail = YES;
        }
    } else if ([item.videoId length] > 0) {
        item.kind = YTMItemSong;
    }

    // 3. Колонки текста (flexColumns + fixedColumns)
    NSArray *flex = [YTJson arrayIn:r key:@"flexColumns"];
    for (NSUInteger i = 0; i < [flex count]; i++) {
        NSDictionary *col = [YTJson objectIn:[flex objectAtIndex:i]
                                         key:@"musicResponsiveListItemFlexColumnRenderer"];
        NSDictionary *textObj = [YTJson objectIn:col key:@"text"];
        NSString *colText = YTMRunsText(textObj);

        if (i == 0) {
            item.title = colText;
            // Иногда watchEndpoint / browseEndpoint лежит только в run[0] первой колонки.
            NSArray *runs = [YTJson arrayIn:textObj key:@"runs"];
            for (NSDictionary *run in runs) {
                NSDictionary *nav = [YTJson objectIn:run key:@"navigationEndpoint"];
                NSDictionary *w = [YTJson objectIn:nav key:@"watchEndpoint"];
                NSDictionary *b = [YTJson objectIn:nav key:@"browseEndpoint"];
                if ([item.videoId length] == 0 && w != nil) {
                    item.videoId = [YTJson textIn:w key:@"videoId"];
                    if ([item.playlistId length] == 0) {
                        item.playlistId = [YTJson textIn:w key:@"playlistId"];
                    }
                    item.kind = YTMItemSong;
                }
                if ([item.browseId length] == 0 && b != nil) {
                    item.browseId = [YTJson textIn:b key:@"browseId"];
                    item.params = [YTJson textIn:b key:@"params"];
                }
            }
        } else if (i == 1) {
            item.subtitle = colText;
            NSArray *runs = [YTJson arrayIn:textObj key:@"runs"];
            for (NSDictionary *run in runs) {
                NSString *rt = [YTJson textIn:run key:@"text"];
                NSDictionary *nav = [YTJson objectIn:run key:@"navigationEndpoint"];
                NSDictionary *b = [YTJson objectIn:nav key:@"browseEndpoint"];
                if (b != nil) {
                    NSString *bid = [YTJson textIn:b key:@"browseId"];
                    NSDictionary *cfg = [YTJson objectIn:[YTJson objectIn:b
                        key:@"browseEndpointContextSupportedConfigs"]
                        key:@"browseEndpointContextMusicConfig"];
                    NSString *pt = [YTJson textIn:cfg key:@"pageType"];
                    if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_ARTIST"] && [item.artistName length] == 0) {
                        item.artistName = YTSafeText(rt);
                        item.artistBrowseId = bid;
                    } else if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_ALBUM"] && [item.albumName length] == 0) {
                        item.albumName = YTSafeText(rt);
                        item.albumBrowseId = bid;
                    }
                }
            }
        } else if (i == 2 && [item.subtitle length] == 0) {
            item.subtitle = colText;
        }
    }

    NSArray *fixed = [YTJson arrayIn:r key:@"fixedColumns"];
    for (NSDictionary *fc in fixed) {
        NSDictionary *col = [YTJson objectIn:fc key:@"musicResponsiveListItemFixedColumnRenderer"];
        NSString *t = YTMRunsText([YTJson objectIn:col key:@"text"]);
        if ([t rangeOfString:@":"].location != NSNotFound && [item.duration length] == 0) {
            item.duration = t;
        }
    }

    // Проверяем плейлистовую кнопку, если видео нет (например, альбом в списке альбомов)
    if ([item.videoId length] == 0 && [item.playlistId length] == 0 && watchPl != nil) {
        item.playlistId = [YTJson textIn:watchPl key:@"playlistId"];
    }

    // Отметка Explicit
    NSArray *badges = [YTJson arrayIn:r key:@"badges"];
    if ([badges count] > 0) {
        item.isExplicit = YES;
    }

    // Если у элемента альбом/плейлист на самом деле нет videoId и pageType не задан:
    if ([item.videoId length] == 0 && [item.browseId length] == 0 && [item.playlistId length] == 0) {
        // Внутри страницы альбома watchEndpoint может лежать в playlistItemData.videoId
        NSDictionary *pid = [YTJson objectIn:r key:@"playlistItemData"];
        NSString *vid = [YTJson textIn:pid key:@"videoId"];
        if ([vid length] > 0) {
            item.videoId = vid;
            item.kind = YTMItemSong;
        }
    }

    if ([item.title length] == 0 && [item.videoId length] == 0 && [item.browseId length] == 0) {
        return nil;
    }

    return item;
}

+ (YTMItem *)fromNavigationButton:(NSDictionary *)r {
    if (![r isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    YTMItem *item = [[YTMItem alloc] init];
    item.kind = YTMItemMood;
    item.title = YTMRunsText([YTJson objectIn:r key:@"buttonText"]);

    NSDictionary *solid = [YTJson objectIn:r key:@"solid"];
    NSNumber *stripe = [solid objectForKey:@"leftStripeColor"];
    if ([stripe isKindOfClass:[NSNumber class]]) {
        item.stripeColor = [stripe unsignedIntValue];
    }

    NSDictionary *cmd = [YTJson objectIn:r key:@"clickCommand"];
    NSDictionary *browse = [YTJson objectIn:cmd key:@"browseEndpoint"];
    item.browseId = [YTJson textIn:browse key:@"browseId"];
    item.params = [YTJson textIn:browse key:@"params"];

    return ([item.title length] > 0) ? item : nil;
}

+ (YTMItem *)fromPlaylistPanelVideo:(NSDictionary *)r {
    if (![r isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    YTMItem *item = [[YTMItem alloc] init];
    item.kind = YTMItemSong;
    item.title = YTMRunsText([YTJson objectIn:r key:@"title"]);
    item.subtitle = YTMRunsText([YTJson objectIn:r key:@"longBylineText"]);
    if ([item.subtitle length] == 0) {
        item.subtitle = YTMRunsText([YTJson objectIn:r key:@"shortBylineText"]);
    }
    item.duration = YTMRunsText([YTJson objectIn:r key:@"lengthText"]);
    item.thumbnail = YTMBestThumbnail([YTJson objectIn:r key:@"thumbnail"]);

    NSDictionary *nav = [YTJson objectIn:r key:@"navigationEndpoint"];
    NSDictionary *watch = [YTJson objectIn:nav key:@"watchEndpoint"];
    item.videoId = [YTJson textIn:watch key:@"videoId"];
    if ([item.videoId length] == 0) {
        item.videoId = [YTJson textIn:r key:@"videoId"];
    }
    item.playlistId = [YTJson textIn:watch key:@"playlistId"];

    NSArray *runs = [YTJson arrayIn:[YTJson objectIn:r key:@"longBylineText"] key:@"runs"];
    for (NSDictionary *run in runs) {
        NSDictionary *b = [YTJson objectIn:[YTJson objectIn:run key:@"navigationEndpoint"] key:@"browseEndpoint"];
        if (b != nil) {
            NSString *bid = [YTJson textIn:b key:@"browseId"];
            NSDictionary *cfg = [YTJson objectIn:[YTJson objectIn:b
                key:@"browseEndpointContextSupportedConfigs"]
                key:@"browseEndpointContextMusicConfig"];
            NSString *pt = [YTJson textIn:cfg key:@"pageType"];
            if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_ARTIST"] && [item.artistName length] == 0) {
                item.artistName = YTSafeText([YTJson textIn:run key:@"text"]);
                item.artistBrowseId = bid;
            } else if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_ALBUM"] && [item.albumName length] == 0) {
                item.albumName = YTSafeText([YTJson textIn:run key:@"text"]);
                item.albumBrowseId = bid;
            }
        }
    }

    if ([item.artistName length] == 0) {
        item.artistName = YTMRunsText([YTJson objectIn:r key:@"shortBylineText"]);
    }

    return ([item.videoId length] > 0) ? item : nil;
}

@end

@implementation YTMChip
@end

@implementation YTMShelf
@end

@implementation YTMPage
@end
