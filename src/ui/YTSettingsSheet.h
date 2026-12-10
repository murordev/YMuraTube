#import <UIKit/UIKit.h>
@interface YTSheetRow : NSObject
@property (nonatomic, copy) NSString *icon;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *value;
@property (nonatomic, assign) BOOL chevron;
@property (nonatomic, assign) BOOL checkable;
@property (nonatomic, assign) BOOL checked;
@property (nonatomic, copy) dispatch_block_t action;
@property (nonatomic, copy) NSString *avatar;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, assign) BOOL isNote;
+ (YTSheetRow *)section:(NSString *)icon
                  title:(NSString *)title
                  value:(NSString *)value
                 action:(dispatch_block_t)action;
+ (YTSheetRow *)command:(NSString *)icon
                  title:(NSString *)title
                 action:(dispatch_block_t)action;
+ (YTSheetRow *)account:(NSString *)title
               subtitle:(NSString *)subtitle
                 avatar:(NSString *)avatar
                 picked:(BOOL)picked
                 action:(dispatch_block_t)action;
+ (YTSheetRow *)choice:(NSString *)title
                picked:(BOOL)picked
                action:(dispatch_block_t)action;
+ (YTSheetRow *)note:(NSString *)text;
+ (YTSheetRow *)back:(dispatch_block_t)action;
@end
@interface YTSettingsSheet : UIView
- (id)initWithDark:(BOOL)dark;
- (BOOL)isOpen;
- (void)openIn:(UIView *)host;
- (void)close;
- (void)setTitle:(NSString *)title rows:(NSArray *)rows;
- (void)retitleRowAt:(NSUInteger)index to:(NSString *)title;
- (void)setTitle:(NSString *)title text:(NSString *)text;
- (void)setTitle:(NSString *)title note:(NSString *)note text:(NSString *)text;
@end
