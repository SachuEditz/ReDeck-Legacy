#import "ReDeckAuth.h"
#import "DeckMusic.h"
#import <QuartzCore/QuartzCore.h>
#import "ReDeckTheme.h"
#import "DeckSpotify.h"
#define ACCENT RD_ACCENT
static NSString *Str(id x) { return [x isKindOfClass:[NSString class]] ? x : @""; }
static NSString *Escape(NSString *s) {
    NSMutableString *r=[NSMutableString string];
    const unsigned char *p=(const unsigned char *)[s UTF8String];
    for (;p && *p;p++) [r appendFormat:@"%%%02X",(unsigned int)*p];
    return r;
}
static NSData *Decode(NSString *s) {
    if (![s length] || [s length]>2700000) return nil;
    NSMutableData *out=[NSMutableData dataWithCapacity:[s length]*3/4];
    unsigned int acc=0; int bits=0;
    const unsigned char *p=(const unsigned char *)[s UTF8String];
    for (;p && *p;p++) {
        int c=*p,v=-1;
        if(c>='A'&&c<='Z')v=c-'A'; else if(c>='a'&&c<='z')v=c-'a'+26;
        else if(c>='0'&&c<='9')v=c-'0'+52; else if(c=='+')v=62; else if(c=='/')v=63;
        else if(c=='=')break; else return nil;
        acc=(acc<<6)|(unsigned int)v; bits+=6;
        if(bits>=8){bits-=8; unsigned char b=(acc>>bits)&255; [out appendBytes:&b length:1];}
    }
    return out;
}
static NSString *Time(double x) { int n=(int)MAX(0,x); return [NSString stringWithFormat:@"%d:%02d",n/60,n%60]; }
@interface DeckMusic ()
- (void)request:(NSString *)path action:(BOOL)post;
- (void)render:(NSDictionary *)d;
- (void)advancedRequest:(NSString *)path post:(BOOL)post;
- (void)advancedButtons;
- (void)advancedState;
- (void)spotifyClose;
- (void)advancedQueue;
- (NSArray *)queueRows:(NSInteger)section;
- (void)clearQueueSelection;
- (void)clearQueueSnapshot;
- (void)confirmQueueAction:(NSString *)action;
@end
@implementation DeckMusic
- (UILabel *)label:(CGFloat)size color:(UIColor *)color {
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor=[UIColor clearColor]; l.textColor=color; l.font=RDFont(size,NO);
    l.textAlignment=NSTextAlignmentCenter; l.adjustsFontSizeToFitWidth=YES; [self addSubview:l]; return l;
}
- (UIButton *)button:(NSString *)title action:(SEL)sel {
    UIButton *b=[[[UIButton alloc] initWithFrame:CGRectZero] autorelease];
    RDCard(b,8); b.backgroundColor=RD_PANEL;
    [b setTitle:title forState:UIControlStateNormal]; [b setTitleColor:ACCENT forState:UIControlStateNormal];
    [b setTitleColor:[UIColor grayColor] forState:UIControlStateDisabled];
    b.titleLabel.font=RDFont(14,YES);
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside]; [self addSubview:b]; return b;
}
- (id)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])) {
        self.backgroundColor=RD_BG;
        _art=[[[UIImageView alloc] initWithFrame:CGRectZero] autorelease]; RDCard(_art,9); _art.clipsToBounds=YES;
        _art.backgroundColor=RD_PANEL;
        _art.contentMode=UIViewContentModeScaleAspectFit; [self addSubview:_art];
        _song=[self label:21 color:[UIColor whiteColor]]; _song.text=@"Now playing";
        _artist=[self label:14 color:ACCENT]; _status=[self label:12 color:[UIColor lightGrayColor]];
        _elapsed=[self label:12 color:[UIColor lightGrayColor]]; _total=[self label:12 color:[UIColor lightGrayColor]];
        _progress=[[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault] autorelease];
        _progress.progressTintColor=RD_RED; _progress.trackTintColor=RD_BORDER; [self addSubview:_progress];
        _previous=[self button:@"Previous" action:@selector(previous)];
        _toggle=[self button:@"Play / Pause" action:@selector(toggle)];
        _next=[self button:@"Next" action:@selector(next)];
        _source=[self button:@"Select player" action:@selector(selectPlayer)];
        _previous.enabled=_toggle.enabled=_next.enabled=NO;

        _advancedButton=[self button:@"Advanced" action:@selector(advancedOpen)];
        _advancedButton.enabled=NO;
        _advanced=[[[UIScrollView alloc] initWithFrame:CGRectZero] autorelease];
        _advanced.backgroundColor=self.backgroundColor; _advanced.hidden=YES; [self addSubview:_advanced];
        _advancedBack=[self button:@"Back" action:@selector(advancedClose)];
        _gamingButton=[self button:@"Gaming: unknown" action:@selector(advancedGamingToggle)];
        _shuffleButton=[self button:@"Shuffle" action:@selector(advancedShuffle)];
        _repeatButton=[self button:@"Repeat" action:@selector(advancedRepeat)];
        _refreshButton=[self button:@"Refresh controls" action:@selector(advancedState)];
        _queueButton=[self button:@"Playing Next" action:@selector(advancedQueue)];
        _advancedStatus=[self label:12 color:[UIColor lightGrayColor]]; _advancedStatus.numberOfLines=2;
        for(UIView *v in [NSArray arrayWithObjects:_advancedBack,_gamingButton,_shuffleButton,_repeatButton,_refreshButton,_queueButton,_advancedStatus,nil]) [_advanced addSubview:v];
        _seek=[[[UISlider alloc] initWithFrame:CGRectZero] autorelease]; _seek.minimumTrackTintColor=ACCENT;
        [_seek addTarget:self action:@selector(advancedSeek) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside]; [_advanced addSubview:_seek];
        _queueIndex=-1;
        _queueOpen=[self button:@"Open on PC" action:@selector(queueOpenPanel)];
        _queuePlay=[self button:@"Play" action:@selector(queuePlay)];
        _queueRemove=[self button:@"Remove" action:@selector(queueRemove)];
        _queueSelection=[self label:12 color:ACCENT]; _queueSelection.text=@"Select a manual song below";
        for(UIView *v in [NSArray arrayWithObjects:_queueOpen,_queuePlay,_queueRemove,_queueSelection,nil]) [_advanced addSubview:v];
        _queueTable=[[[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain] autorelease];
        _queueTable.dataSource=self; _queueTable.delegate=self; _queueTable.rowHeight=48;
        _queueTable.backgroundColor=self.backgroundColor; _queueTable.separatorColor=[UIColor darkGrayColor];
        [_advanced addSubview:_queueTable];
        [self advancedButtons];

    } return self;
}
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(w<10 || h<10)return;
    BOOL wide=w>380;
    _advanced.frame=self.bounds;
    if(_spotifyView) _spotifyView.frame=self.bounds;
    if(wide){
        CGFloat a=MIN(h-16,w*.40); CGFloat x=a+22, cw=w-x-10;
        _art.frame=CGRectMake(10,(h-a)/2,a,a);
        _song.frame=CGRectMake(x,8,cw,42); _artist.frame=CGRectMake(x,50,cw,28);
        _progress.frame=CGRectMake(x,82,cw,8); _elapsed.frame=CGRectMake(x,91,65,18); _total.frame=CGRectMake(w-75,91,65,18);
        CGFloat bw=(cw-12)/3;
        _previous.frame=CGRectMake(x,114,bw,38); _toggle.frame=CGRectMake(x+bw+6,114,bw,38); _next.frame=CGRectMake(x+2*(bw+6),114,bw,38);
        _source.frame=CGRectMake(x,158,(cw-6)/2,32); _advancedButton.frame=CGRectMake(x+(cw+6)/2,158,(cw-6)/2,32);
        _status.frame=CGRectMake(x,195,cw,24);
        CGFloat left=w*.47, right=w-left-12, half=(left-24)/2;
        _advancedBack.frame=CGRectMake(8,4,half,36); _gamingButton.frame=CGRectMake(16+half,4,half,36);
        _shuffleButton.frame=CGRectMake(8,45,half,36); _repeatButton.frame=CGRectMake(16+half,45,half,36);
        _seek.frame=CGRectMake(12,86,left-24,36);
        _refreshButton.frame=CGRectMake(8,126,half,36); _queueButton.frame=CGRectMake(16+half,126,half,36);
        _advancedStatus.frame=CGRectMake(8,166,left-16,48);
        CGFloat third=(right-8)/3;
        _queueOpen.frame=CGRectMake(left,4,third,36); _queuePlay.frame=CGRectMake(left+third+4,4,third,36); _queueRemove.frame=CGRectMake(left+2*(third+4),4,third,36);
        _queueSelection.frame=CGRectMake(left,42,right,26);
        _queueTable.frame=CGRectMake(left,70,right,MAX(100,h-74)); _advanced.contentSize=CGSizeMake(w,MAX(h,224));
    }else{
    CGFloat a=MAX(40,MIN(w-40,h-175));
    _art.frame=CGRectMake((w-a)/2,4,a,a);
    CGFloat y=a+6;
    _song.frame=CGRectMake(12,y,w-24,29); _artist.frame=CGRectMake(12,y+29,w-24,22);
    _progress.frame=CGRectMake(16,y+56,w-32,9);
    _elapsed.frame=CGRectMake(12,y+65,65,18); _total.frame=CGRectMake(w-77,y+65,65,18);
    CGFloat bw=(w-32)/3;
    _previous.frame=CGRectMake(8,y+86,bw,36); _toggle.frame=CGRectMake(16+bw,y+86,bw,36); _next.frame=CGRectMake(24+2*bw,y+86,bw,36);
    _source.frame=CGRectMake(12,y+127,w-24,28); _status.frame=CGRectMake(8,y+156,w-16,16);

    _source.frame=CGRectMake(8,y+127,(w-24)/2,28);
    _advancedButton.frame=CGRectMake(w/2+4,y+127,(w-24)/2,28);
    _advanced.frame=self.bounds;
    if(_spotifyView) _spotifyView.frame=self.bounds;
    CGFloat half=(w-24)/2;
    _advancedBack.frame=CGRectMake(8,4,half,44); _gamingButton.frame=CGRectMake(w/2+4,4,half,44);
    _shuffleButton.frame=CGRectMake(8,54,half,44); _repeatButton.frame=CGRectMake(w/2+4,54,half,44);
    _seek.frame=CGRectMake(16,104,w-32,44);
    _refreshButton.frame=CGRectMake(8,154,half,44); _queueButton.frame=CGRectMake(w/2+4,154,half,44);
    _advancedStatus.frame=CGRectMake(8,200,w-16,36);
    CGFloat third=(w-32)/3;
    _queueOpen.frame=CGRectMake(8,240,third,44); _queuePlay.frame=CGRectMake(16+third,240,third,44); _queueRemove.frame=CGRectMake(24+2*third,240,third,44);
    _queueSelection.frame=CGRectMake(8,288,w-16,24);
    CGFloat qh=MAX(220,h-316); _queueTable.frame=CGRectMake(8,316,w-16,qh);
    _advanced.contentSize=CGSizeMake(w,316+qh);

    }
}
- (void)clearTrack {
    [_track release]; _track=nil; [_artTrack release]; _artTrack=nil; _art.image=nil;
    [_session release]; _session=nil; _artWanted=NO; _playing=NO; _position=0; _duration=0;
    _previous.enabled=_toggle.enabled=_next.enabled=NO; _advancedButton.enabled=NO;
}
- (void)render:(NSDictionary *)d {
    if (![[d objectForKey:@"available"] boolValue]) { [self clearTrack]; _song.text=@"No media session"; _artist.text=@"Open a player on Windows"; return; }
    NSString *sid=Str([d objectForKey:@"id"]), *title=Str([d objectForKey:@"title"]), *artist=Str([d objectForKey:@"artist"]), *album=Str([d objectForKey:@"album"]);
    NSString *key=[NSString stringWithFormat:@"%@\n%@\n%@\n%@",sid,title,artist,album];
    if (![_track isEqualToString:key]) { [_track release]; _track=[key copy]; [_artTrack release]; _artTrack=nil; _art.image=nil; }
    [_session release]; _session=[sid copy];
    _advancedButton.enabled=[sid hasPrefix:@"AppleInc.AppleMusic"] || [sid caseInsensitiveCompare:@"Spotify.exe"]==NSOrderedSame;
    _song.text=[title length]?title:@"Unknown track";
    _artist.text=[album length]?[NSString stringWithFormat:@"%@ - %@",artist,album]:artist;
    _playing=[[d objectForKey:@"status"] intValue]==4;
    _position=[[d objectForKey:@"position"] doubleValue]; _duration=[[d objectForKey:@"duration"] doubleValue]; _anchor=[NSDate timeIntervalSinceReferenceDate];
    NSDictionary *c=[d objectForKey:@"controls"];
    _toggle.enabled=[[c objectForKey:@"toggle"] boolValue]; _next.enabled=[[c objectForKey:@"next"] boolValue]; _previous.enabled=[[c objectForKey:@"previous"] boolValue];
    [_toggle setTitle:_playing?@"Pause":@"Play" forState:UIControlStateNormal];
    _artWanted=[[d objectForKey:@"has_artwork"] boolValue] && ![_artTrack isEqualToString:_track];
    [_source setTitle:[sid hasPrefix:@"AppleInc.AppleMusic"]?@"Apple Music (change)":@"Select player" forState:UIControlStateNormal];
}
- (void)tick {
    if(self.hidden || [UIApplication sharedApplication].applicationState!=UIApplicationStateActive)return;
    if(_advancedMode)return;
    NSTimeInterval now=[NSDate timeIntervalSinceReferenceDate];
    double p=_position+(_playing?MAX(0,now-_anchor):0); if(_duration>0)p=MIN(p,_duration);
    _elapsed.text=Time(p); _total.text=Time(_duration); _progress.progress=_duration>0?p/_duration:0;
    if(_busy)return;
    if(_artWanted && _session){_artWanted=NO; [self request:[@"/api/music/artwork?id=" stringByAppendingString:Escape(_session)] action:NO]; return;}
    if(now>=_due){_due=now+4; [self request:_selected?[@"/api/music?id=" stringByAppendingString:Escape(_selected)]:@"/api/music" action:NO];}
}
- (void)performAction:(NSString *)a { if(!_busy && _session) [self request:[NSString stringWithFormat:@"/api/music?action=%@&id=%@",a,Escape(_session)] action:YES]; }
- (void)toggle { [self performAction:@"toggle"]; }
- (void)next { [self performAction:@"next"]; }
- (void)previous { [self performAction:@"previous"]; }
- (void)selectPlayer { if(!_busy) [self request:@"/api/music/sessions" action:NO]; }
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    if(a.tag==343){
        NSString *path=[[_queuePending retain] autorelease];
        [_queuePending release]; _queuePending=nil;
        if(i==1 && [path length] && !_busy && _advancedMode && !self.hidden && _advancedKnown && !_advancedGaming)
            [self advancedRequest:path post:YES];
        return;
    }
    if(i==0)return;
    [_selected release]; _selected=nil;
    if(i>=2 && (NSUInteger)(i-2)<[_sessions count]) _selected=[[_sessions objectAtIndex:i-2] copy];
    [self clearTrack]; _due=0; [self tick];
}
- (void)request:(NSString *)path action:(BOOL)post {
    _busy=YES;
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"http://127.0.0.1:18780" stringByAppendingString:path]] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
    RDApplyAuth(r); [r setHTTPMethod:post?@"POST":@"GET"]; if(post)[r setHTTPBody:[NSData data]];
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error){
        _busy=NO;
        if(self.hidden)return;
        NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        id d=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        if(error || code!=200 || ![d isKindOfClass:[NSDictionary class]]) { _status.text=@"Music request failed / disconnected"; _due=[NSDate timeIntervalSinceReferenceDate]+5; if(!code){[self clearTrack];} return; }
        _status.text=@"USB connected";
        if(post){_due=0; [self tick]; return;}
        if([path hasPrefix:@"/api/music/artwork"]){
            NSData *bytes=Decode(Str([d objectForKey:@"artwork"])); _art.image=bytes?[UIImage imageWithData:bytes]:nil;
            [_artTrack release]; _artTrack=[_track copy];
        } else if([path isEqualToString:@"/api/music/sessions"]){
            [_sessions release]; _sessions=[[d objectForKey:@"sessions"] copy];
            UIAlertView *a=[[[UIAlertView alloc] initWithTitle:@"Media player" message:nil delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:@"Follow Windows",nil] autorelease];
            for(NSString *s in _sessions)[a addButtonWithTitle:[s hasPrefix:@"AppleInc.AppleMusic"]?@"Apple Music":s]; [a show];
        } else [self render:d];
    }];
}

- (void)advancedOpen {
    if (_busy) return;
    if([_session length] && [_session caseInsensitiveCompare:@"Spotify.exe"]==NSOrderedSame) {
        if(!_spotifyView) {
            _spotifyView=[[DeckSpotify alloc] initWithFrame:self.bounds target:self action:@selector(spotifyClose)];
            [self addSubview:_spotifyView];
        }
        _advancedMode=YES; _advanced.hidden=YES;
        [self bringSubviewToFront:_spotifyView]; [_spotifyView open];
        return;
    }
    if(![_session hasPrefix:@"AppleInc.AppleMusic"]) return;
    _advanced.hidden=NO; [self bringSubviewToFront:_advanced];
    _advancedMode=YES; _advancedGaming=YES; _advancedKnown=NO; _queueRefreshAfterState=NO; [self clearQueueSnapshot];
    [self advancedState];
}
- (void)spotifyClose {
    [_spotifyView close]; _advancedMode=NO; _due=0; [self tick];
}
- (void)advancedClose {
    _advanced.hidden=YES; _advancedMode=NO; _queueRefreshAfterState=NO; [self clearQueueSnapshot]; _due=0; [self tick];
}
- (void)advancedState { if(!_busy) [self advancedRequest:@"/api/music/apple" post:NO]; }
- (void)advancedQueue { if(!_busy) [self advancedRequest:@"/api/music/queue" post:NO]; }
- (void)advancedGamingToggle {
    if(!_busy && _advancedKnown) [self advancedRequest:_advancedGaming?@"/api/music/gaming?enabled=0":@"/api/music/gaming?enabled=1" post:YES];
}
- (void)advancedShuffle { if(!_busy && _advancedKnown && !_advancedGaming) [self advancedRequest:@"/api/music/apple?action=shuffle" post:YES]; }
- (void)advancedRepeat { if(!_busy && _advancedKnown && !_advancedGaming) [self advancedRequest:@"/api/music/apple?action=repeat" post:YES]; }
- (void)advancedSeek { if(!_busy && _advancedKnown && !_advancedGaming) [self advancedRequest:[NSString stringWithFormat:@"/api/music/apple?action=seek&value=%.0f",_seek.value] post:YES]; }
- (void)advancedButtons {
    BOOL ready=_advancedKnown && !_busy;
    _gamingButton.enabled=ready;
    _shuffleButton.enabled=_repeatButton.enabled=_seek.enabled=ready && !_advancedGaming;
    _queueButton.enabled=_refreshButton.enabled=!_busy;
    BOOL edit=ready && !_advancedGaming;
    _queueOpen.enabled=edit;
    _queuePlay.enabled=_queueRemove.enabled=edit && _queueIndex>=0 && (NSUInteger)_queueIndex<[[self queueRows:0] count];
    if(!edit && !_busy)[self clearQueueSelection];
    [_gamingButton setTitle:!_advancedKnown?@"Gaming: unknown":(_advancedGaming?@"Gaming: ON":@"Gaming: OFF") forState:UIControlStateNormal];
}
- (void)advancedRequest:(NSString *)path post:(BOOL)post {
    if(_busy)return;
    BOOL queuePost=post && [path hasPrefix:@"/api/music/queue?"];
    if(queuePost || [path isEqualToString:@"/api/music/queue"]) [self clearQueueSnapshot];
    _busy=YES; [self advancedButtons]; _advancedStatus.text=@"Loading...";
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"http://127.0.0.1:18780" stringByAppendingString:path]] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:35];
    RDApplyAuth(r); [r setHTTPMethod:post?@"POST":@"GET"]; if(post)[r setHTTPBody:[NSData data]];
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error){
        _busy=NO;
        if(!_advancedMode || self.hidden){[self advancedButtons];return;}
        NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        id d=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        if(error || code!=200 || ![d isKindOfClass:[NSDictionary class]]) {
            NSString *msg=[d isKindOfClass:[NSDictionary class]]?Str([d objectForKey:@"error"]):@"";
            _advancedStatus.text=[msg length]?msg:@"Request failed. Refresh before retrying.";
            _queueRefreshAfterState=NO;
            if(post || [path isEqualToString:@"/api/music/apple"])_advancedKnown=NO;
            [self advancedButtons];return;
        }
        if(queuePost){
            BOOL opening=[path isEqualToString:@"/api/music/queue?action=open"];
            BOOL verified=[[d objectForKey:@"ok"] boolValue] && (opening?[[d objectForKey:@"panel_open"] boolValue]:[[d objectForKey:@"verified"] boolValue]);
            if(!verified){_advancedKnown=NO; _advancedStatus.text=@"Outcome unverified. Refresh before retrying."; [self advancedButtons]; return;}
            _queueRefreshAfterState=YES;
        }
        if(post){_advancedKnown=NO; [self advancedState];return;}
        if([path isEqualToString:@"/api/music/apple"]){
            _advancedKnown=YES; _advancedGaming=[[d objectForKey:@"gaming"] boolValue];
            [_shuffleButton setTitle:[[d objectForKey:@"shuffle"] boolValue]?@"Shuffle ON":@"Shuffle OFF" forState:UIControlStateNormal];
            [_repeatButton setTitle:Str([d objectForKey:@"repeat"]) forState:UIControlStateNormal];
            _seek.minimumValue=[[d objectForKey:@"minimum"] floatValue]; _seek.maximumValue=MAX(_seek.minimumValue,[[d objectForKey:@"maximum"] floatValue]); _seek.value=[[d objectForKey:@"position"] floatValue];
            _advancedStatus.text=_advancedGaming?@"Gaming protects foreground apps":@"Advanced actions may switch windows";
            if(_queueRefreshAfterState){_queueRefreshAfterState=NO; [self advancedQueue]; return;}
        }else{
            [self clearQueueSnapshot];
            NSDictionary *queues=[d objectForKey:@"queues"];
            if(![[d objectForKey:@"available"] boolValue] || ![queues isKindOfClass:[NSDictionary class]]) {
                _advancedStatus.text=@"Queue unavailable. Open on PC (Gaming OFF), then refresh.";
            }else{
                // Keep only well-formed entries without changing their original indices.
                NSMutableDictionary *valid=[NSMutableDictionary dictionary];
                for(NSString *key in [NSArray arrayWithObjects:@"manual",@"regular",@"autoplay",nil]){
                    id rows=[queues objectForKey:key];
                    if(![rows isKindOfClass:[NSArray class]])continue;
                    BOOL good=YES;
                    for(id row in rows) if(![row isKindOfClass:[NSDictionary class]]){good=NO;break;}
                    if(good)[valid setObject:rows forKey:key];
                }
                _queueData=[valid copy];
                _advancedStatus.text=@"Partial queue snapshot. Tap Playing Next to refresh.";
                [_queueTable reloadData];
                [_queueTable setContentOffset:CGPointZero animated:NO];
            }
        }
        [self advancedButtons];
    }];
}


- (NSString *)queueKey:(NSInteger)section {
    switch(section) { case 0: return @"manual"; case 1: return @"regular"; case 2: return @"autoplay"; default: return @""; }
}
- (NSArray *)queueRows:(NSInteger)section {
    id rows=[_queueData objectForKey:[self queueKey:section]];
    return [rows isKindOfClass:[NSArray class]]?rows:[NSArray array];
}
- (void)clearQueueSelection {
    _queueIndex=-1;
    NSIndexPath *p=[_queueTable indexPathForSelectedRow];
    if(p) [_queueTable deselectRowAtIndexPath:p animated:NO];
    _queueSelection.text=@"Select a manual song below";
}
- (void)clearQueueSnapshot {
    [self clearQueueSelection];
    [_queueData release]; _queueData=nil;
    [_queueTable reloadData];
}
- (void)queueOpenPanel {
    if(!_busy && _advancedKnown && !_advancedGaming)
        [self advancedRequest:@"/api/music/queue?action=open" post:YES];
}
- (void)queuePlay { [self confirmQueueAction:@"play"]; }
- (void)queueRemove { [self confirmQueueAction:@"remove"]; }
- (void)confirmQueueAction:(NSString *)action {
    NSArray *rows=[self queueRows:0];
    if(_busy || !_advancedMode || self.hidden || !_advancedKnown || _advancedGaming || _queueIndex<0 || (NSUInteger)_queueIndex >= [rows count]) return;
    NSDictionary *item=[rows objectAtIndex:_queueIndex];
    NSString *label=Str([item objectForKey:@"label"]);
    if(![label length])return;
    NSUInteger matches=0;
    for(NSDictionary *row in rows) if([label isEqualToString:Str([row objectForKey:@"label"])]) matches++;
    if(matches!=1){_advancedStatus.text=@"Duplicate song identity. Cannot safely edit."; return;}
    [_queuePending release];
    _queuePending=[[NSString stringWithFormat:@"/api/music/queue?action=%@&section=manual&index=%ld&label=%@",action,(long)_queueIndex,Escape(label)] copy];
    BOOL removing=[action isEqualToString:@"remove"];
    NSString *message=[NSString stringWithFormat:@"%@\n%@\n\nApple Music may take window focus.%@",Str([item objectForKey:@"title"]),Str([item objectForKey:@"artist_album"]),removing?@" Removes from Playing Next only.":@""];
    UIAlertView *a=[[[UIAlertView alloc] initWithTitle:removing?@"Remove queued song?":@"Play queued song?" message:message delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:removing?@"Remove":@"Play",nil] autorelease];
    a.tag=343; [a show];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [[self queueRows:section] count]; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSUInteger n=[[self queueRows:section] count];
    NSString *name=section==0?@"Manual":(section==1?@"Regular":@"AutoPlay");
    return [NSString stringWithFormat:@"%@ (%lu exposed)",name,(unsigned long)n];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"queueSong"];
    if(!cell) cell=[[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"queueSong"] autorelease];
    NSDictionary *item=[[self queueRows:indexPath.section] objectAtIndex:indexPath.row];
    cell.backgroundColor=RD_PANEL;
    cell.textLabel.textColor=[UIColor whiteColor]; cell.textLabel.font=RDFont(14,YES);
    cell.detailTextLabel.textColor=ACCENT; cell.detailTextLabel.font=RDFont(11,NO);
    cell.textLabel.text=Str([item objectForKey:@"title"]);
    cell.detailTextLabel.text=[NSString stringWithFormat:@"%@   %@",Str([item objectForKey:@"duration"]),Str([item objectForKey:@"artist_album"])];
    cell.selectionStyle=indexPath.section==0?UITableViewCellSelectionStyleBlue:UITableViewCellSelectionStyleNone;
    return cell;
}
- (NSIndexPath *)tableView:(UITableView *)tableView willSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    return !_busy && _advancedKnown && !_advancedGaming && indexPath.section==0?indexPath:nil;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray *rows=[self queueRows:0];
    if(indexPath.section!=0 || (NSUInteger)indexPath.row >= [rows count])return;
    _queueIndex=indexPath.row;
    _queueSelection.text=Str([[rows objectAtIndex:_queueIndex] objectForKey:@"title"]);
    [self advancedButtons];
}

- (void)dealloc { [_spotifyView release]; _queueTable.delegate=nil; _queueTable.dataSource=nil; [_queueData release]; [_queuePending release]; [_session release]; [_track release]; [_artTrack release]; [_selected release]; [_sessions release]; [super dealloc]; }
@end
