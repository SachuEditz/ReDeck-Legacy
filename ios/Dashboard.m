#import "ReDeckAuth.h"
#import "Dashboard.h"
#import "DeckControls.h"
#import "DeckMusic.h"
#import "DeckLyrics.h"
#import "DeckOBS.h"
#import "DeckApps.h"
#import "DeckStats.h"
#import "DeckClock.h"
#import <QuartzCore/QuartzCore.h>
#import "ReDeckTheme.h"

#define PC360BG RD_BG
#define PC360ACCENT RD_ACCENT
static UIFont *PC360Font(CGFloat size,BOOL bold) {
    UIFont *f=[UIFont fontWithName:bold?@"AvenirNext-DemiBold":@"AvenirNext-Medium" size:size];
    return f?:[UIFont systemFontOfSize:size];
}
@interface PCSlateIcon : UIView { NSInteger _kind; UIColor *_ink; }
- (id)initWithKind:(NSInteger)kind color:(UIColor *)color;
@end
@implementation PCSlateIcon
- (id)initWithKind:(NSInteger)kind color:(UIColor *)color{
    if((self=[super initWithFrame:CGRectZero])){_kind=kind;_ink=[color retain];self.backgroundColor=[UIColor clearColor];self.opaque=NO;self.userInteractionEnabled=NO;self.contentMode=UIViewContentModeRedraw;}return self;
}
- (void)drawRect:(CGRect)r{
    CGContextRef c=UIGraphicsGetCurrentContext();if(!c)return;
    CGFloat scale=MIN(self.bounds.size.width,self.bounds.size.height)/32;
    CGContextTranslateCTM(c,(self.bounds.size.width-32*scale)/2,(self.bounds.size.height-32*scale)/2);CGContextScaleCTM(c,scale,scale);
    CGContextSetStrokeColorWithColor(c,_ink.CGColor);CGContextSetFillColorWithColor(c,_ink.CGColor);CGContextSetLineWidth(c,2.4);CGContextSetLineCap(c,kCGLineCapRound);CGContextSetLineJoin(c,kCGLineJoinRound);
    switch(_kind){
        case 1:
            for(int i=0;i<3;i++){CGFloat x=7+i*9,y=9+(i%2)*12;CGContextMoveToPoint(c,x,4);CGContextAddLineToPoint(c,x,28);CGContextStrokePath(c);CGContextFillEllipseInRect(c,CGRectMake(x-3.5,y-3.5,7,7));}break;
        case 2:
            CGContextMoveToPoint(c,12,24);CGContextAddLineToPoint(c,12,7);CGContextAddLineToPoint(c,27,4);CGContextAddLineToPoint(c,27,21);CGContextStrokePath(c);CGContextFillEllipseInRect(c,CGRectMake(4,21,10,7));CGContextFillEllipseInRect(c,CGRectMake(19,18,10,7));break;
        case 3:
            for(int i=0;i<4;i++){CGContextMoveToPoint(c,4,6+i*6);CGContextAddLineToPoint(c,i==3?20:28,6+i*6);CGContextStrokePath(c);}break;
        case 4:
            CGContextStrokeRect(c,CGRectMake(3,7,20,18));CGContextMoveToPoint(c,23,12);CGContextAddLineToPoint(c,30,8);CGContextAddLineToPoint(c,30,24);CGContextAddLineToPoint(c,23,20);CGContextStrokePath(c);break;
        case 5:
            for(int i=0;i<4;i++)CGContextStrokeRect(c,CGRectMake(4+(i%2)*14,4+(i/2)*14,10,10));break;
        default:
            CGContextStrokeEllipseInRect(c,CGRectMake(3,3,26,26));CGContextMoveToPoint(c,16,8);CGContextAddLineToPoint(c,16,16);CGContextAddLineToPoint(c,23,20);CGContextStrokePath(c);break;
    }
}
- (void)dealloc{[_ink release];[super dealloc];}
@end
static NSString *PCSlatePercent(id v){return [v isKindOfClass:[NSNumber class]]?[NSString stringWithFormat:@"%.0f%%",[v doubleValue]]:@"—";}
@interface Dashboard ()
- (void)goHome;
- (void)pairDevice;
- (void)updateClock:(NSTimer *)timer;
@end
@implementation Dashboard
- (UILabel *)label:(CGFloat)size color:(UIColor *)color {
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor=[UIColor clearColor]; l.textColor=color; l.font=PC360Font(size,NO);
    l.textAlignment=NSTextAlignmentCenter; l.adjustsFontSizeToFitWidth=YES; [self.view addSubview:l]; return l;
}
- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom]; b.backgroundColor=RD_PANEL;
    RDCard(b,9); b.titleLabel.font=PC360Font(16,YES); b.titleLabel.numberOfLines=2;
    b.titleLabel.textAlignment=NSTextAlignmentCenter; [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal]; [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b]; return b;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor=PC360BG;
    _titleLabel=[self label:20 color:[UIColor whiteColor]]; _titleLabel.font=PC360Font(20,YES); _titleLabel.text=@"ReDeck Legacy";
    _brandMark=[[[UIImageView alloc] initWithImage:[UIImage imageNamed:@"ReDeckMark.png"]] autorelease];
    _brandMark.contentMode=UIViewContentModeScaleAspectFit; _brandMark.userInteractionEnabled=NO;
    [self.view addSubview:_brandMark];
    _timeLabel=[self label:44 color:[UIColor whiteColor]];
    _dateLabel=[self label:13 color:PC360ACCENT]; _connection=[self label:12 color:RD_AMBER]; _connection.text=RDPairingKey()?@"Checking USB":@"Pair iPod ›";
    _connection.userInteractionEnabled=YES;
    _connection.accessibilityTraits=UIAccessibilityTraitButton;
    _connection.accessibilityHint=@"Tap to enter the Windows pairing code";
    UITapGestureRecognizer *pair=[[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pairDevice)] autorelease];
    [_connection addGestureRecognizer:pair];
    _homeButton=[self button:@"‹ Home" action:@selector(goHome)]; _clockExit=[self button:@"‹ Home" action:@selector(goHome)];
    NSArray *names=[NSArray arrayWithObjects:@"Mixer",@"Music",@"Lyrics",@"OBS Studio",@"Apps",@"Clock",nil];
    NSArray *colors=[NSArray arrayWithObjects:RD_ACCENT,RD_ACCENT,RD_ACCENT,RD_ACCENT,RD_ACCENT,RD_ACCENT,nil];
    NSMutableArray *tiles=[NSMutableArray array]; NSUInteger i=0;
    for(NSString *name in names){
        UIButton *b=[self button:@"" action:@selector(tile:)]; b.tag=++i; b.accessibilityLabel=name;
        PCSlateIcon *icon=[[[PCSlateIcon alloc] initWithKind:i color:[colors objectAtIndex:i-1]] autorelease];icon.tag=101;[b addSubview:icon];
        UILabel *caption=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];caption.tag=102;caption.backgroundColor=[UIColor clearColor];caption.font=PC360Font(13,YES);caption.textColor=[UIColor whiteColor];caption.text=name;caption.textAlignment=NSTextAlignmentCenter;[b addSubview:caption];[tiles addObject:b];
    }
    _tiles=[tiles copy];
    _statsButton=[self button:@"" action:@selector(tile:)];_statsButton.tag=7;_statsButton.accessibilityLabel=@"PC performance";
    _statsCaption=[self label:11 color:[UIColor lightGrayColor]];_statsCaption.text=@"PC performance  ›";
    _cpuMini=[self label:12 color:[UIColor whiteColor]];_ramMini=[self label:12 color:[UIColor whiteColor]];
    _cpuMini.text=@"CPU —";_ramMini.text=@"RAM —";
    _cpuBar=[[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault] autorelease];_cpuBar.progressTintColor=RD_RED; _cpuBar.trackTintColor=RD_BORDER;
    _ramBar=[[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault] autorelease];_ramBar.progressTintColor=RD_MUTED; _ramBar.trackTintColor=RD_BORDER;
    [self.view addSubview:_cpuBar];[self.view addSubview:_ramBar];
    for(UIView *v in [NSArray arrayWithObjects:_statsCaption,_cpuMini,_ramMini,_cpuBar,_ramBar,nil])v.userInteractionEnabled=NO;
    _statsView=[[DeckStats alloc] initWithFrame:CGRectZero];_statsView.hidden=YES;[self.view addSubview:_statsView];
    _deskClock=[[DeckClock alloc] initWithFrame:CGRectZero target:self action:@selector(goHome)];[self.view addSubview:_deskClock];
    _controls=[[DeckControls alloc] initWithFrame:CGRectZero]; [self.view addSubview:_controls];
    _music=[[DeckMusic alloc] initWithFrame:CGRectZero]; [self.view addSubview:_music];
    _lyricsView=[[DeckLyrics alloc] initWithFrame:CGRectZero target:self action:@selector(goHome)]; [self.view addSubview:_lyricsView];
    _obsView=[[DeckOBS alloc] initWithFrame:CGRectZero target:self action:@selector(goHome)]; [self.view addSubview:_obsView];
    _appsView=[[DeckApps alloc] initWithFrame:CGRectZero target:self action:@selector(goHome)]; [self.view addSubview:_appsView];
    _controls.hidden=_music.hidden=_lyricsView.hidden=_obsView.hidden=_appsView.hidden=YES;
    _timeFormatter=[[NSDateFormatter alloc] init]; [_timeFormatter setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"] autorelease]]; [_timeFormatter setDateFormat:@"h:mm a"];
    _dateFormatter=[[NSDateFormatter alloc] init]; [_dateFormatter setDateFormat:@"EEEE, MMMM d"];
    [self updateClock:nil]; [self.view setNeedsLayout];
}
- (void)pairMessage:(NSString *)title detail:(NSString *)detail {
    UIAlertView *alert=[[[UIAlertView alloc] initWithTitle:title message:detail delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] autorelease];
    [alert show];
}
- (void)pairDevice {
    if(_pairBusy)return;
    UIAlertView *alert=[[[UIAlertView alloc] initWithTitle:@"Pair ReDeck"
        message:@"On Windows, open ReDeck 4.3 and tap Pair iPod. Enter the six-digit code within 90 seconds."
        delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:@"Pair",nil] autorelease];
    alert.alertViewStyle=UIAlertViewStylePlainTextInput;
    UITextField *field=[alert textFieldAtIndex:0];
    field.autocorrectionType=UITextAutocorrectionTypeNo;
    field.keyboardType=UIKeyboardTypeNumberPad;
    field.placeholder=@"Six digits";
    alert.tag=430;
    [alert show];
}
- (void)alertView:(UIAlertView *)alert clickedButtonAtIndex:(NSInteger)index {
    if(alert.tag!=430 || index==alert.cancelButtonIndex || _pairBusy)return;
    NSString *code=[[alert textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *other=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    if([code length]!=6 || [code rangeOfCharacterFromSet:other].location!=NSNotFound){
        [self pairMessage:@"Invalid code" detail:@"Enter exactly six digits, including any leading zero."];return;
    }
    _pairBusy=YES;
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"http://127.0.0.1:18780/api/pair/claim"] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8];
    [r setHTTPMethod:@"POST"];
    [r setHTTPBody:[NSData data]];
    [r setValue:@"1" forHTTPHeaderField:@"X-Deck"];
    [r setValue:code forHTTPHeaderField:@"X-ReDeck-Pair-Code"];
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response,NSData *data,NSError *error){
        _pairBusy=NO;
        NSInteger status=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        NSURL *url=[response URL];
        if(error || status==0){
            [self pairMessage:@"Pairing unavailable" detail:@"Connect USB and start the ReDeck 4.3 companion, then open a new code."];return;
        }
        if(status!=200 || ![[url scheme] isEqualToString:@"http"] || ![[url host] isEqualToString:@"127.0.0.1"] || ![[url port] isEqualToNumber:@18780] || ![[url path] isEqualToString:@"/api/pair/claim"]){
            [self pairMessage:@"Code not accepted" detail:@"The code may be incorrect, expired or already used. Open a new code on Windows."];return;
        }
        id json=(data && [data length]<4096)?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        id key=[json isKindOfClass:[NSDictionary class]]?[json objectForKey:@"key"]:nil;
        if(![key isKindOfClass:[NSString class]] || !RDStorePairingKey(key)){
            [self pairMessage:@"Pairing not saved" detail:@"The iPod could not save the credential securely. Verify app signing and open a new code."];return;
        }
        _connection.text=@"Checking USB";_healthDue=0;
        [self updateClock:nil];
    }];
}
- (void)tile:(UIButton *)b {
    if(_page)return; _page=b.tag;
    [self.view setNeedsLayout]; [self.view layoutIfNeeded];
    if(_page==3)[_lyricsView open];
    if(_page==4)[_obsView open];
    if(_page==5)[_appsView open];
    if(_page==6)[_deskClock open];
    if(_page==7)_healthDue=0;
    [self updateClock:nil];
}
- (void)goHome {
    if(_page==3)[_lyricsView close];
    if(_page==4)[_obsView close];
    if(_page==5)[_appsView close];
    if(_page==6)[_deskClock close];
    _page=0; _healthDue=0;
    [self.view setNeedsLayout]; [self.view layoutIfNeeded]; [self updateClock:nil];
}
- (void)updateClock:(NSTimer *)timer {
    NSDate *now=[NSDate date]; _timeLabel.text=[_timeFormatter stringFromDate:now]; _dateLabel.text=[_dateFormatter stringFromDate:now];
    if(_page==6)[_deskClock tick:now];
    if(_page==1)[_controls tick];
    if(_page==2)[_music tick];
    if((_page==0 || _page==7) && !_healthBusy && self.view.window && [UIApplication sharedApplication].applicationState==UIApplicationStateActive && [NSDate timeIntervalSinceReferenceDate]>=_healthDue){
        _healthBusy=YES; _healthDue=[NSDate timeIntervalSinceReferenceDate]+(_page==7?2:4);
        NSString *mode=_page==7?[_statsView selectedMode]:@"cpu";
        NSString *url=[NSString stringWithFormat:@"http://127.0.0.1:18780/api/stats?gpu_mode=%@",mode];
        NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:url] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8];
        RDApplyAuth(r);
        [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response,NSData *data,NSError *error){
            _healthBusy=NO;
            NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
            id json=(!error && data && [data length]<100000)?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
            BOOL ok=code==200 && [json isKindOfClass:[NSDictionary class]] && [[json objectForKey:@"available"] boolValue];
            _connection.text=ok?@"USB connected":(!RDPairingKey() || code==401 ? @"Pair iPod ›":@"Offline · Pair");
            _connection.textColor=ok?RD_GREEN:RD_AMBER;
            NSDictionary *metrics=ok?json:nil;
            if(_page==7){
                if([mode isEqualToString:[_statsView selectedMode]])[_statsView updateMetrics:metrics];
                else _healthDue=0;
            }
            id cpu=[[metrics objectForKey:@"cpu"] objectForKey:@"load"],ram=[[metrics objectForKey:@"ram"] objectForKey:@"load"];
            _cpuMini.text=[@"CPU " stringByAppendingString:PCSlatePercent(cpu)];_ramMini.text=[@"RAM " stringByAppendingString:PCSlatePercent(ram)];
            _cpuBar.progress=[cpu isKindOfClass:[NSNumber class]]?[cpu floatValue]/100:0;_ramBar.progress=[ram isKindOfClass:[NSNumber class]]?[ram floatValue]/100:0;
        }];
    }
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated]; [self updateClock:nil];
    if(!_didShowBrand){
        _didShowBrand=YES;
        UIView *splash=[[[UIView alloc] initWithFrame:self.view.bounds] autorelease];
        splash.backgroundColor=RD_BG; splash.userInteractionEnabled=NO;
        splash.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        UIImageView *mark=[[[UIImageView alloc] initWithImage:[UIImage imageNamed:@"ReDeckMark.png"]] autorelease];
        mark.contentMode=UIViewContentModeScaleAspectFit;
        CGFloat cx=CGRectGetMidX(splash.bounds),cy=CGRectGetMidY(splash.bounds);
        mark.frame=CGRectMake(cx-42,cy-75,84,84);
        mark.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin|UIViewAutoresizingFlexibleRightMargin|UIViewAutoresizingFlexibleTopMargin|UIViewAutoresizingFlexibleBottomMargin;
        [splash addSubview:mark];
        UILabel *brand=[[[UILabel alloc] initWithFrame:CGRectMake(0,cy+5,splash.bounds.size.width,40)] autorelease];
        brand.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleTopMargin|UIViewAutoresizingFlexibleBottomMargin;
        brand.backgroundColor=[UIColor clearColor]; brand.textAlignment=NSTextAlignmentCenter;
        brand.text=@"ReDeck Legacy"; brand.textColor=RD_INK; brand.font=RDFont(25,YES);
        [splash addSubview:brand]; [self.view addSubview:splash];
        [UIView animateWithDuration:.25 delay:.20 options:UIViewAnimationOptionAllowUserInteraction animations:^{splash.alpha=0;} completion:^(BOOL finished){[splash removeFromSuperview];}];
    }
    if(!_clockTimer)_clockTimer=[[NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(updateClock:) userInfo:nil repeats:YES] retain];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated]; [_clockTimer invalidate]; [_clockTimer release]; _clockTimer=nil;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height; BOOL wide=w>h;
    BOOL home=_page==0, clock=_page==6, bar=_page==1 || _page==2 || _page==7;
    self.view.backgroundColor=clock?[UIColor blackColor]:PC360BG;
    _brandMark.hidden=!home; _titleLabel.hidden=!(home || bar); _connection.hidden=!home; _timeLabel.hidden=_dateLabel.hidden=!home;
    _homeButton.hidden=!bar; _clockExit.hidden=YES;
    _deskClock.hidden=!clock;_deskClock.frame=self.view.bounds;
    _statsView.hidden=_page!=7; _statsView.frame=CGRectMake(0,40,w,MAX(1,h-40));
    _statsButton.hidden=_statsCaption.hidden=_cpuMini.hidden=_ramMini.hidden=_cpuBar.hidden=_ramBar.hidden=!home;
    _controls.hidden=_page!=1; _music.hidden=_page!=2; _lyricsView.hidden=_page!=3; _obsView.hidden=_page!=4; _appsView.hidden=_page!=5;
    _homeButton.frame=CGRectMake(9,4,76,32); _clockExit.frame=CGRectMake(9,5,76,32);
    _controls.frame=_music.frame=CGRectMake(0,40,w,MAX(1,h-40));
    _lyricsView.frame=_obsView.frame=_appsView.frame=self.view.bounds;
    _titleLabel.text=bar?(_page==1?@"Mixer":_page==2?@"Music":@"PC performance"):@"ReDeck Legacy";
    _titleLabel.textAlignment=bar?NSTextAlignmentCenter:NSTextAlignmentLeft;
    _brandMark.frame=CGRectMake(10,5,28,28);
    _titleLabel.font=RDFont(bar?20:18,YES);
    _titleLabel.frame=bar?CGRectMake(88,4,w-176,32):CGRectMake(42,5,MAX(1,w*.63-42),29);
    _connection.textAlignment=NSTextAlignmentRight;_connection.frame=CGRectMake(w*.63,5,w*.37-12,29);
    CGFloat top=wide?120:145, gap=8, margin=12;
    CGFloat lw=wide?w*.50:w*.53, sx=lw+8, sw=w-sx-12;
    _timeLabel.font=PC360Font(clock?(wide?91:62):(wide?38:33),NO);
    _timeLabel.frame=clock?CGRectMake(8,h/2-65,w-16,112):CGRectMake(8,40,lw-10,wide?50:55);
    _dateLabel.frame=clock?CGRectMake(8,h/2+45,w-16,25):CGRectMake(8,wide?91:95,lw-10,26);
    _statsButton.frame=CGRectMake(sx,38,sw,wide?75:96);
    _statsCaption.frame=CGRectMake(sx+5,39,sw-10,17);
    _cpuMini.frame=CGRectMake(sx+8,57,sw-16,17);_cpuBar.frame=CGRectMake(sx+9,75,sw-18,5);
    _ramMini.frame=CGRectMake(sx+8,83,sw-16,17);_ramBar.frame=CGRectMake(sx+9,102,sw-18,5);
    NSInteger cols=wide?3:2, rows=wide?2:3;
    CGFloat tw=(w-2*margin-(cols-1)*gap)/cols, th=MAX(35,(h-top-12-(rows-1)*gap)/rows);
    for(NSUInteger i=0;i<[_tiles count];i++){
        UIButton *b=[_tiles objectAtIndex:i]; b.hidden=!home;
        b.frame=CGRectMake(margin+(i%cols)*(tw+gap),top+(i/cols)*(th+gap),tw,th);
        CGFloat icon=MIN(32,MAX(19,th-26));
        [b viewWithTag:101].frame=CGRectMake((tw-icon)/2,MAX(3,(th-icon-22)/2),icon,icon);
        [b viewWithTag:102].frame=CGRectMake(3,th-25,tw-6,21);
    }
    if(bar){[self.view bringSubviewToFront:_homeButton];[self.view bringSubviewToFront:_titleLabel];}
    if(clock)[self.view bringSubviewToFront:_deskClock];
}
- (BOOL)shouldAutorotate{return YES;}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations{return UIInterfaceOrientationMaskAllButUpsideDown;}
- (void)dealloc {
    [_clockTimer invalidate]; [_clockTimer release];
    [_lyricsView close]; [_obsView close]; [_appsView close];
    [_deskClock close]; [_deskClock release];
    [_lyricsView release]; [_obsView release]; [_appsView release]; [_statsView release]; [_controls release]; [_music release];
    [_tiles release]; [_timeFormatter release]; [_dateFormatter release]; [super dealloc];
}
@end
