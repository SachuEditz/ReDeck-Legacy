#import <UIKit/UIKit.h>
@interface DeckControls : UIScrollView <UIAlertViewDelegate>
{
    UILabel *_status;
    UISlider *_master, *_bright;
    UIButton *_mute;
    UILabel *_masterLabel, *_brightLabel;
    NSMutableArray *_rows, *_pending;
    NSArray *_appIDs;
    UIView *_appArea;
    UILabel *_appsTitle;
    NSArray *_fixedFrames, *_appFrames;
    CGFloat _appHeight;
    UISlider *_mic;
    UIButton *_micMute;
    UILabel *_micLabel, *_micName;
    NSString *_deviceRequest;
    NSArray *_devicePaths;
    NSTimeInterval _micDue;
    BOOL _busy;
    NSTimeInterval _audioDue, _brightDue;
}
- (void)tick;
@end
