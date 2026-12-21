#import <UIKit/UIKit.h>

@interface DeckOBS : UIView <UITableViewDataSource, UITableViewDelegate, UIAlertViewDelegate, UITextFieldDelegate> {
    id _backTarget;
    SEL _backAction;
    UIButton *_back, *_refresh, *_live, *_record, *_replay, *_save;
    UILabel *_heading, *_status, *_stats;
    UISegmentedControl *_tabs;
    UITextField *_search;
    UITableView *_table;
    NSDictionary *_state;
    NSArray *_rows, *_filtered;
    NSString *_sourceScene, *_pending;
    UIAlertView *_alert;
    NSTimer *_timer;
    NSUInteger _generation;
    BOOL _busy, _ready, _loadList, _posting;
    NSInteger _tab;
    NSTimeInterval _due;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action;
- (void)open;
- (void)close;
@end
