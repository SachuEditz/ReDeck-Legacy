#import "ReDeckAuth.h"
#import "DeckControls.h"
#import <QuartzCore/QuartzCore.h>
#import "ReDeckTheme.h"

#define ACCENT RD_ACCENT
#define PANEL RD_PANEL

@interface DeckSlider : UISlider { NSString *_endpoint; UILabel *_caption; }
@property(nonatomic, copy) NSString *endpoint;
@property(nonatomic, assign) UILabel *caption;
@end
@implementation DeckSlider
@synthesize endpoint = _endpoint, caption = _caption;
- (void)dealloc { [_endpoint release]; [super dealloc]; }
@end

@interface DeckButton : UIButton { NSString *_endpoint; }
@property(nonatomic, copy) NSString *endpoint;
@end
@implementation DeckButton
@synthesize endpoint = _endpoint;
- (void)dealloc { [_endpoint release]; [super dealloc]; }
@end

static NSString *Encoded(NSString *s) {
    NSMutableString *out = [NSMutableString string];
    const unsigned char *p = (const unsigned char *)[s UTF8String];
    for (; p && *p; ++p) {
        unsigned char c = *p;
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
            (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.')
            [out appendFormat:@"%c", c];
        else [out appendFormat:@"%%%02X", (unsigned int)c];
    }
    return out;
}

@interface DeckControls ()
- (void)sendPath:(NSString *)path post:(BOOL)post;
- (void)pump;
- (void)renderAudio:(NSDictionary *)data;
- (void)renderMic:(NSDictionary *)data;
- (void)captureAppFrames:(CGFloat)height;
- (void)showDevices:(NSDictionary *)data direction:(NSString *)direction;
@end

@implementation DeckControls
- (UILabel *)label:(NSString *)text frame:(CGRect)frame parent:(UIView *)parent {
    UILabel *l = [[[UILabel alloc] initWithFrame:frame] autorelease];
    l.text = text; l.font = [UIFont fontWithName:@"AvenirNext-Medium" size:13] ?: [UIFont systemFontOfSize:13];
    l.backgroundColor = [UIColor clearColor]; l.textColor = [UIColor whiteColor];
    l.autoresizingMask = UIViewAutoresizingNone; l.adjustsFontSizeToFitWidth=YES;
    [parent addSubview:l]; return l;
}
- (DeckButton *)button:(NSString *)title path:(NSString *)path frame:(CGRect)frame parent:(UIView *)parent {
    DeckButton *b = [[[DeckButton alloc] initWithFrame:frame] autorelease];
    b.backgroundColor = PANEL; RDCard(b,8); b.titleLabel.adjustsFontSizeToFitWidth=YES; b.titleLabel.font = [UIFont fontWithName:@"AvenirNext-DemiBold" size:13] ?: [UIFont boldSystemFontOfSize:13];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:ACCENT forState:UIControlStateNormal];
    b.endpoint = path;
    [b addTarget:self action:@selector(buttonTap:) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:b]; return b;
}
- (DeckSlider *)slider:(NSString *)path label:(UILabel *)label frame:(CGRect)frame parent:(UIView *)parent {
    DeckSlider *s = [[[DeckSlider alloc] initWithFrame:frame] autorelease];
    s.minimumValue = 0; s.maximumValue = 100; s.minimumTrackTintColor = ACCENT;
    s.endpoint = path; s.caption = label; s.enabled = NO;
    [s addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [s addTarget:self action:@selector(sliderDone:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [parent addSubview:s]; return s;
}
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor]; self.alwaysBounceVertical = YES;
        _rows = [[NSMutableArray alloc] init]; _pending = [[NSMutableArray alloc] init];
        _status = [self label:@"Connecting over USB..." frame:CGRectMake(12,0,296,34) parent:self];
        _status.textColor = ACCENT; _status.numberOfLines = 2; _status.font = [UIFont systemFontOfSize:11];
        [self label:@"Master volume" frame:CGRectMake(12,35,200,20) parent:self];
        _masterLabel = [self label:@"--" frame:CGRectMake(255,35,53,20) parent:self];
        _masterLabel.textAlignment = NSTextAlignmentRight;
        _master = [self slider:@"/api/master?value=" label:_masterLabel frame:CGRectMake(12,57,210,34) parent:self];
        _mute = [self button:@"Mute" path:@"/api/master?mute=toggle" frame:CGRectMake(232,57,76,34) parent:self];
        _mute.enabled = NO;
        [self label:@"Brightness" frame:CGRectMake(12,97,200,20) parent:self];
        _brightLabel = [self label:@"--" frame:CGRectMake(255,97,53,20) parent:self];
        _brightLabel.textAlignment = NSTextAlignmentRight;
        _bright = [self slider:@"/api/brightness?value=" label:_brightLabel frame:CGRectMake(12,119,296,34) parent:self];
        _bright.minimumValue = 5;
        [self button:@"Previous" path:@"/api/key/previous" frame:CGRectMake(12,163,94,42) parent:self];
        [self button:@"Play / Pause" path:@"/api/key/play_pause" frame:CGRectMake(113,163,94,42) parent:self];
        [self button:@"Next" path:@"/api/key/next" frame:CGRectMake(214,163,94,42) parent:self];
        [self button:@"Lock PC" path:@"/api/lock" frame:CGRectMake(12,214,296,40) parent:self];
        [self label:@"MICROPHONE" frame:CGRectMake(12,263,220,20) parent:self].textColor = ACCENT;
        _micLabel = [self label:@"--" frame:CGRectMake(255,263,53,20) parent:self];
        _micLabel.textAlignment = NSTextAlignmentRight;
        _micName = [self label:@"Waiting for microphone..." frame:CGRectMake(12,285,296,20) parent:self];
        _micName.font = [UIFont systemFontOfSize:11];
        _mic = [self slider:@"/api/microphone?value=" label:_micLabel frame:CGRectMake(12,307,210,34) parent:self];
        _micMute = [self button:@"Mute mic" path:@"/api/microphone?mute=toggle" frame:CGRectMake(232,307,76,34) parent:self];
        _micMute.enabled = NO;
        [self button:@"Output device" path:@"select:output" frame:CGRectMake(12,350,144,40) parent:self];
        [self button:@"Input device" path:@"select:input" frame:CGRectMake(164,350,144,40) parent:self];
        _appsTitle=[self label:@"APP VOLUME" frame:CGRectMake(12,402,296,22) parent:self]; _appsTitle.textColor=ACCENT;
        _appArea = [[[UIView alloc] initWithFrame:CGRectMake(0,429,320,45)] autorelease];
        [self addSubview:_appArea];
        [self label:@"Start audio on your PC to see apps." frame:CGRectMake(12,0,296,30) parent:_appArea];
        NSMutableArray *snapshot=[NSMutableArray array];
        for(UIView *v in self.subviews)if(v!=_appArea && v!=_appsTitle && ([v isKindOfClass:[UILabel class]] || [v isKindOfClass:[UIControl class]]))
            [snapshot addObject:[NSArray arrayWithObjects:v,[NSValue valueWithCGRect:v.frame],nil]];
        _fixedFrames=[snapshot copy];
        [self captureAppFrames:45];
    }
    return self;
}
- (void)captureAppFrames:(CGFloat)height {
    NSMutableArray *frames=[NSMutableArray array];
    for(UIView *v in _appArea.subviews)[frames addObject:[NSArray arrayWithObjects:v,[NSValue valueWithCGRect:v.frame],nil]];
    [_appFrames release]; _appFrames=[frames copy]; _appHeight=height; [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(w<10 || h<10)return;
    BOOL wide=w>380;
    CGFloat left=wide?w*.51:w, right=wide?w-left:w;
    for(NSArray *row in _fixedFrames){
        UIView *v=[row objectAtIndex:0]; CGRect r=[[row objectAtIndex:1] CGRectValue];
        r.origin.x*=left/320; r.size.width*=left/320; v.frame=r;
    }
    _appsTitle.frame=CGRectMake(wide?left+10:12,wide?8:402,right-22,22);
    _appArea.frame=CGRectMake(wide?left:0,wide?34:429,right,_appHeight);
    for(NSArray *row in _appFrames){
        UIView *v=[row objectAtIndex:0]; CGRect r=[[row objectAtIndex:1] CGRectValue];
        r.origin.x*=right/320; r.size.width*=right/320; v.frame=r;
    }
    CGFloat height=wide?MAX(400,44+_appHeight):439+_appHeight;
    CGSize size=CGSizeMake(w,MAX(h,height));
    if(!CGSizeEqualToSize(self.contentSize,size))self.contentSize=size;
}
- (void)sliderChanged:(DeckSlider *)s {
    s.caption.text = [NSString stringWithFormat:@"%d%%", (int)(s.value+0.5f)];
}
- (void)enqueue:(NSString *)path {
    if (!path) return;
    if ([_pending count] >= 12) { _status.text = @"Busy. Try again shortly."; return; }
    [_pending addObject:path]; [self pump];
}
- (void)sliderDone:(DeckSlider *)s {
    [self enqueue:[s.endpoint stringByAppendingFormat:@"%d",(int)(s.value+0.5f)]];
}
- (void)buttonTap:(DeckButton *)b {
    if ([b.endpoint hasPrefix:@"select:"]) {
        [_deviceRequest release];
        _deviceRequest = [[b.endpoint substringFromIndex:7] copy];
        [self pump]; return;
    }
    if ([b.endpoint isEqualToString:@"/api/lock"]) {
        UIAlertView *a = [[[UIAlertView alloc] initWithTitle:@"Lock PC?" message:nil delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:@"Lock",nil] autorelease];
        [a show]; return;
    }
    [self enqueue:b.endpoint];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)index {
    if (a.tag == 32) {
        if (index > 0 && (NSUInteger)(index-1) < [_devicePaths count])
            [self enqueue:[_devicePaths objectAtIndex:(NSUInteger)(index-1)]];
        [_devicePaths release]; _devicePaths = nil;
        return;
    }
    if (index != a.cancelButtonIndex) [self enqueue:@"/api/lock"];
}
- (BOOL)trackingSlider {
    if (_master.tracking || _bright.tracking || _mic.tracking) return YES;
    for (NSDictionary *r in _rows) if ([[r objectForKey:@"slider"] isTracking]) return YES;
    return NO;
}
- (void)applyVolume:(NSDictionary *)d slider:(DeckSlider *)s button:(UIButton *)b {
    if (!s.tracking) { s.value = [[d objectForKey:@"volume"] floatValue]; [self sliderChanged:s]; }
    s.enabled = YES; b.enabled = YES;
    [b setTitle:[[d objectForKey:@"muted"] boolValue]?@"Muted":@"Mute" forState:UIControlStateNormal];
}
- (void)renderAudio:(NSDictionary *)data {
    if (![[data objectForKey:@"available"] boolValue]) {
        _status.text = @"USB connected; PC audio unavailable";
        _master.enabled = NO; _mute.enabled = NO;
        for (NSDictionary *r in _rows) { [[r objectForKey:@"slider"] setEnabled:NO]; [[r objectForKey:@"button"] setEnabled:NO]; }
        return;
    }
    [self applyVolume:[data objectForKey:@"master"] slider:(DeckSlider *)_master button:_mute];
    NSArray *apps = [data objectForKey:@"apps"];
    if (![apps isKindOfClass:[NSArray class]]) return;
    NSMutableArray *ids = [NSMutableArray array];
    for (NSDictionary *a in apps) [ids addObject:[a objectForKey:@"id"]];
    if (![_appIDs isEqualToArray:ids]) {
        if ([self trackingSlider]) return;
        [_appIDs release]; _appIDs = [ids copy];
        for (UIView *v in [[_appArea.subviews copy] autorelease]) [v removeFromSuperview];
        [_rows removeAllObjects];
        CGFloat y = 0;
        for (NSDictionary *a in apps) {
            NSString *base = [@"/api/app?id=" stringByAppendingString:Encoded([a objectForKey:@"id"])];
            [self label:[a objectForKey:@"name"] frame:CGRectMake(12,y,235,20) parent:_appArea];
            UILabel *l = [self label:@"--" frame:CGRectMake(255,y,53,20) parent:_appArea];
            l.textAlignment = NSTextAlignmentRight;
            DeckSlider *s = [self slider:[base stringByAppendingString:@"&value="] label:l frame:CGRectMake(12,y+22,210,32) parent:_appArea];
            DeckButton *b = [self button:@"Mute" path:[base stringByAppendingString:@"&mute=toggle"] frame:CGRectMake(232,y+22,76,32) parent:_appArea];
            [_rows addObject:[NSDictionary dictionaryWithObjectsAndKeys:s,@"slider",b,@"button",nil]];
            y += 63;
        }
        if (!y) { [self label:@"No active audio sessions yet." frame:CGRectMake(12,0,296,30) parent:_appArea]; y=35; }
        [self captureAppFrames:y];
    }
    for (NSUInteger i=0; i<[_rows count]; ++i) {
        NSDictionary *r = [_rows objectAtIndex:i];
        [self applyVolume:[apps objectAtIndex:i] slider:[r objectForKey:@"slider"] button:[r objectForKey:@"button"]];
    }
}
- (void)renderMic:(NSDictionary *)data {
    if (![[data objectForKey:@"volume"] isKindOfClass:[NSNumber class]] ||
        ![[data objectForKey:@"muted"] isKindOfClass:[NSNumber class]]) return;
    [self applyVolume:data slider:(DeckSlider *)_mic button:_micMute];
    [_micMute setTitle:[[data objectForKey:@"muted"] boolValue]?@"Mic muted":@"Mute mic" forState:UIControlStateNormal];
    id name = [data objectForKey:@"name"];
    _micName.text = [name isKindOfClass:[NSString class]]?name:@"Microphone";
}
- (void)showDevices:(NSDictionary *)data direction:(NSString *)direction {
    NSDictionary *group = [data objectForKey:direction];
    if (![group isKindOfClass:[NSDictionary class]]) return;
    NSArray *devices = [group objectForKey:@"devices"];
    if (![devices isKindOfClass:[NSArray class]]) return;
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:[direction isEqualToString:@"output"]?@"Output device":@"Input device" message:@"Choose the Windows default device. Apps may need to reconnect." delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:nil] autorelease];
    a.tag = 32;
    NSMutableArray *paths = [NSMutableArray array];
    for (NSDictionary *d in devices) {
        NSString *ident = [d objectForKey:@"id"], *name = [d objectForKey:@"name"];
        if (![ident isKindOfClass:[NSString class]] || ![name isKindOfClass:[NSString class]]) continue;
        if ([ident isEqual:[group objectForKey:@"default"]]) {
            a.message = [NSString stringWithFormat:@"Current: %@",name];
            continue;
        }
        [a addButtonWithTitle:name];
        [paths addObject:[NSString stringWithFormat:@"/api/devices?direction=%@&id=%@",direction,Encoded(ident)]];
    }
    if (![paths count]) a.message = [NSString stringWithFormat:@"%@\nNo other active devices.",a.message?:@""];
    [_devicePaths release]; _devicePaths = [paths copy];
    [a show];
}
- (void)pump {
    if (_busy) return;
    if (self.hidden || [UIApplication sharedApplication].applicationState != UIApplicationStateActive) { [_pending removeAllObjects]; [_deviceRequest release]; _deviceRequest=nil; return; }
    if ([_pending count]) {
        NSString *p = [[[_pending objectAtIndex:0] retain] autorelease];
        [_pending removeObjectAtIndex:0]; [self sendPath:p post:YES]; return;
    }
    if (_deviceRequest && !_devicePaths) {
        NSString *direction = [[_deviceRequest retain] autorelease];
        [_deviceRequest release]; _deviceRequest=nil;
        [self sendPath:[@"/api/devices?picker=" stringByAppendingString:direction] post:NO]; return;
    }
    if ([self trackingSlider]) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now >= _audioDue) { _audioDue=now+4; [self sendPath:@"/api/audio" post:NO]; }
    else if (now >= _micDue) { _micDue=now+6; [self sendPath:@"/api/microphone" post:NO]; }
    else if (now >= _brightDue) { _brightDue=now+20; [self sendPath:@"/api/brightness" post:NO]; }
}
- (void)tick { [self pump]; }
- (void)sendPath:(NSString *)path post:(BOOL)post {
    _busy=YES;
    NSString *urlString=[@"http://127.0.0.1:18780" stringByAppendingString:path];
    NSMutableURLRequest *req=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8];
    [req setHTTPMethod:post?@"POST":@"GET"];
    RDApplyAuth(req);
    if (post) [req setHTTPBody:[NSData data]];
    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        _busy=NO;
        NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        id json=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        if (error || code!=200 || ![json isKindOfClass:[NSDictionary class]]) {
            if (!code || [path hasPrefix:@"/api/microphone"]) { _mic.enabled=NO; _micMute.enabled=NO; }
            if (code==401) _status.text=@"PIN required (not supported in this build)";
            else if (code) _status.text=[NSString stringWithFormat:@"PC error %ld: %@",(long)code,[json isKindOfClass:[NSDictionary class]]?([json objectForKey:@"error"]?:@""):@""];
            else _status.text=@"USB disconnected / request timed out";
            if (!code) { _audioDue=[NSDate timeIntervalSinceReferenceDate]+5; _brightDue=_audioDue+2; _micDue=_audioDue+1; }
        } else {
            _status.text=@"USB connected";
            if ([path isEqualToString:@"/api/audio"]) [self renderAudio:json];
            else if ([path hasPrefix:@"/api/microphone"]) {
                [self renderMic:json];
            } else if ([path hasPrefix:@"/api/devices?picker="]) {
                if (!self.hidden && [UIApplication sharedApplication].applicationState == UIApplicationStateActive)
                    [self showDevices:json direction:[path substringFromIndex:[@"/api/devices?picker=" length]]];
            } else if ([path hasPrefix:@"/api/devices?"] && post) {
                _micDue=0; _audioDue=0;
            } else if ([path hasPrefix:@"/api/brightness"]) {
                if (!_bright.tracking) { _bright.value=[[json objectForKey:@"value"] floatValue]; [self sliderChanged:(DeckSlider *)_bright]; }
                _bright.enabled=YES;
            }
            if (post) _audioDue=0;
        }
        if ([_pending count]) [self pump];
    }];
}
- (void)dealloc { [_fixedFrames release]; [_appFrames release]; [_deviceRequest release]; [_devicePaths release]; [_rows release]; [_pending release]; [_appIDs release]; [super dealloc]; }
@end
