#import <UIKit/UIKit.h>
@interface DeckStats : UIView {
    NSArray *_cards;
    UILabel *_gpuName;
    UISegmentedControl *_mode;
}
- (NSString *)selectedMode;
- (void)updateMetrics:(NSDictionary *)metrics;
@end
