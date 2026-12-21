#import "ReDeckAuth.h"
#import "DeckSpotify.h"
#import <QuartzCore/QuartzCore.h>
#import "ReDeckTheme.h"
#define PURPLE RD_ACCENT
static NSString *S(id v) { return [v isKindOfClass:[NSString class]]?v:@""; }
static BOOL B(id v) { return [v respondsToSelector:@selector(boolValue)] && [v boolValue]; }
static NSString *Esc(NSString *s) {
    NSMutableString *r=[NSMutableString string]; const unsigned char *p=(const unsigned char *)[s UTF8String];
    for(;p && *p;p++) [r appendFormat:@"%%%02X",(unsigned int)*p]; return r;
}
static NSString *PCSpotifyDurationText(id s) {
    NSInteger sec=MAX(0,[S(s) integerValue]/1000);
    return [NSString stringWithFormat:@"%ld:%02ld",(long)(sec/60),(long)(sec%60)];
}
@interface DeckSpotify ()
- (void)updateButtons;
- (void)refreshAll;
- (void)request:(NSString *)path post:(BOOL)post;
- (void)clearQueue;
- (void)clearControls;
- (BOOL)active;
- (void)confirm:(NSString *)action;
@end
@implementation DeckSpotify
- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *b=[[[UIButton alloc] initWithFrame:CGRectZero] autorelease];
    RDCard(b,8); b.backgroundColor=RD_PANEL;
    [b setTitle:title forState:UIControlStateNormal]; [b setTitleColor:PURPLE forState:UIControlStateNormal];
    [b setTitleColor:[UIColor grayColor] forState:UIControlStateDisabled];
    b.titleLabel.font=RDFont(13,YES); b.titleLabel.adjustsFontSizeToFitWidth=YES;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside]; [self addSubview:b]; return b;
}
- (UILabel *)label {
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor=[UIColor clearColor]; l.textColor=PURPLE;
    l.textAlignment=NSTextAlignmentCenter; l.font=RDFont(12,NO);
    l.numberOfLines=2; [self addSubview:l]; return l;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action {
    if((self=[super initWithFrame:frame])) {
        _backTarget=target; _backAction=action; _index=-1;
        self.backgroundColor=RD_BG;
        _back=[self button:@"Back" action:@selector(back)];
        _refresh=[self button:@"Refresh" action:@selector(refreshAll)];
        _shuffle=[self button:@"Shuffle" action:@selector(shuffle)];
        _repeat=[self button:@"Repeat" action:@selector(repeat)];
        _add=[self button:@"Add to queue" action:@selector(add)];
        _remove=[self button:@"Remove" action:@selector(remove)];
        _seek=[[[UISlider alloc] initWithFrame:CGRectZero] autorelease]; _seek.minimumTrackTintColor=PURPLE;
        [_seek addTarget:self action:@selector(seek) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside]; [self addSubview:_seek];
        _status=[self label]; _selection=[self label];
        _table=[[[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain] autorelease];
        _table.rowHeight=44; _table.backgroundColor=self.backgroundColor; _table.separatorColor=[UIColor darkGrayColor];
        _table.dataSource=self; _table.delegate=self; [self addSubview:_table];
        [self updateButtons];
    } return self;
}
- (BOOL)active {
    return !self.hidden && !self.superview.hidden && self.window!=nil &&
        [UIApplication sharedApplication].applicationState==UIApplicationStateActive;
}
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(w>380){
        CGFloat left=w*.46, half=(left-24)/2;
        _back.frame=CGRectMake(8,3,half,35); _refresh.frame=CGRectMake(16+half,3,half,35);
        _status.frame=CGRectMake(8,40,left-16,35);
        _shuffle.frame=CGRectMake(8,78,half,34); _repeat.frame=CGRectMake(16+half,78,half,34);
        _seek.frame=CGRectMake(12,116,left-24,35); _selection.frame=CGRectMake(8,154,left-16,30);
        _add.frame=CGRectMake(8,189,half,36); _remove.frame=CGRectMake(16+half,189,half,36);
        _table.frame=CGRectMake(left,4,w-left-8,MAX(1,h-8));
    }else{
    CGFloat half=(w-24)/2;
    _back.frame=CGRectMake(8,3,half,35); _refresh.frame=CGRectMake(w/2+4,3,half,35);
    _status.frame=CGRectMake(8,40,w-16,38);
    _shuffle.frame=CGRectMake(8,80,half,34); _repeat.frame=CGRectMake(w/2+4,80,half,34);
    _seek.frame=CGRectMake(16,116,w-32,40);
    _selection.frame=CGRectMake(8,158,w-16,28);
    _add.frame=CGRectMake(8,188,half,36); _remove.frame=CGRectMake(w/2+4,188,half,36);
    _table.frame=CGRectMake(8,228,w-16,MAX(0,h-228));
    }
}
- (void)clearQueue {
    [_rows release]; _rows=nil; [_stamp release]; _stamp=nil; [_supports release]; _supports=nil;
    _index=-1; _selection.text=@"Select a song below"; [_table reloadData];
}
- (void)clearControls {
    [_control release]; _control=nil; [_trackKey release]; _trackKey=nil;
    [_shuffle setTitle:@"Shuffle" forState:UIControlStateNormal]; [_repeat setTitle:@"Repeat" forState:UIControlStateNormal];
    _seek.value=0;
}
- (void)open {
    self.hidden=NO; _generation++; _busy=NO;
    [self clearQueue]; [self clearControls]; [self refreshAll];
}
- (void)close {
    self.hidden=YES; _generation++; _busy=NO;
    [_pending release]; _pending=nil; [self clearQueue]; [self clearControls];
    _refreshQueueAfterControls=NO;
}
- (void)back { [_backTarget performSelector:_backAction]; }
- (NSDictionary *)selected {
    if(_index<0 || (NSUInteger)_index >= [_rows count])return nil;
    return [_rows objectAtIndex:(NSUInteger)_index];
}
- (void)updateButtons {
    NSDictionary *r=[self selected];
    BOOL ready=!_busy && [_stamp length] && r!=nil;
    _refresh.enabled=!_busy; _table.allowsSelection=!_busy;
    _add.enabled=ready && B([_supports objectForKey:@"add"]) && [S([r objectForKey:@"uri"]) hasPrefix:@"spotify:track:"];
    _remove.enabled=ready && B([_supports objectForKey:@"remove"]) && B([r objectForKey:@"editable"]);
    _seek.enabled=!_busy && [_trackKey length] && B([_control objectForKey:@"seek_enabled"]);
    _shuffle.enabled=!_busy && [_trackKey length] && B([_control objectForKey:@"shuffle_enabled"]);
    _repeat.enabled=!_busy && [_trackKey length] && B([_control objectForKey:@"repeat_enabled"]);
}
- (void)refreshAll {
    if(_busy || ![self active])return;
    [self clearQueue]; [self clearControls];
    _refreshQueueAfterControls=YES;
    [self request:@"/api/music/spotify/controls" post:NO];
}
- (void)shuffle {
    if(_shuffle.enabled && [self active]) [self request:[NSString stringWithFormat:@"/api/music/spotify/controls?action=shuffle&value=%d&track_key=%@",B([_control objectForKey:@"shuffle"])?0:1,Esc(_trackKey)] post:YES];
}
- (void)repeat {
    if(_repeat.enabled && [self active]) {
        NSInteger mode=[[_control objectForKey:@"repeat"] integerValue];
        NSInteger desired=mode==0?2:(mode==2?1:0);
        [self request:[NSString stringWithFormat:@"/api/music/spotify/controls?action=repeat&value=%ld&track_key=%@",(long)desired,Esc(_trackKey)] post:YES];
    }
}
- (void)seek {
    if(_seek.enabled && [self active]) [self request:[NSString stringWithFormat:@"/api/music/spotify/controls?action=seek&value=%.2f&track_key=%@",_seek.value,Esc(_trackKey)] post:YES];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [_rows count]; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c=[tableView dequeueReusableCellWithIdentifier:@"spotifySong"];
    if(!c)c=[[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"spotifySong"] autorelease];
    NSDictionary *r=[_rows objectAtIndex:(NSUInteger)p.row];
    c.backgroundColor=RD_PANEL;
    c.textLabel.textColor=[UIColor whiteColor]; c.textLabel.font=RDFont(13,YES);
    c.detailTextLabel.textColor=PURPLE; c.detailTextLabel.font=RDFont(10,NO);
    c.textLabel.text=S([r objectForKey:@"title"]);
    c.detailTextLabel.text=[NSString stringWithFormat:@"%@ %@%@",PCSpotifyDurationText([r objectForKey:@"duration"]),S([r objectForKey:@"artist"]),B([r objectForKey:@"manual"])?@"  • Queued":@""];
    return c;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)p {
    if(_busy || (NSUInteger)p.row >= [_rows count])return;
    _index=p.row; _selection.text=S([[self selected] objectForKey:@"title"]); [self updateButtons];
}
- (void)add { if(_add.enabled) [self confirm:@"add"]; }
- (void)remove { if(_remove.enabled) [self confirm:@"remove"]; }
- (void)confirm:(NSString *)action {
    if(![self active] || _busy || _pending)return;
    NSDictionary *r=[self selected]; if(!r || ![_stamp length])return;
    _pending=[[NSString stringWithFormat:@"/api/music/spotify/queue?action=%@&stamp=%@&uri=%@&uid=%@",action,Esc(_stamp),Esc(S([r objectForKey:@"uri"])),Esc(S([r objectForKey:@"uid"]))] copy];
    BOOL removing=[action isEqualToString:@"remove"];
    UIAlertView *a=[[[UIAlertView alloc] initWithTitle:removing?@"Remove from queue?":@"Add a copy to queue?" message:S([r objectForKey:@"title"]) delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:removing?@"Remove":@"Add",nil] autorelease];
    [a show];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    NSString *path=[[_pending retain] autorelease]; [_pending release]; _pending=nil;
    if(i==1 && [path length] && !_busy && [self active]) [self request:path post:YES];
}
- (void)request:(NSString *)path post:(BOOL)post {
    if(_busy || ![self active])return;
    BOOL controls=[path hasPrefix:@"/api/music/spotify/controls"];
    BOOL fullRefresh=_refreshQueueAfterControls;
    NSUInteger generation=_generation;
    if(post)[self clearQueue];
    _busy=YES; [self updateButtons]; _status.text=@"Loading...";
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"http://127.0.0.1:18780" stringByAppendingString:path]] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:26];
    RDApplyAuth(r); [r setHTTPMethod:post?@"POST":@"GET"]; if(post)[r setHTTPBody:[NSData data]];
    [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response,NSData *data,NSError *error) {
        if(generation!=_generation)return;
        _busy=NO;
        if(![self active]){[self updateButtons];return;}
        NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        id d=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        BOOL ok=!error && code==200 && [d isKindOfClass:[NSDictionary class]];
        if(!ok) {
            NSString *msg=[d isKindOfClass:[NSDictionary class]]?S([d objectForKey:@"error"]):@"";
            if(controls)[self clearControls]; else [self clearQueue];
            _status.text=[msg length]?msg:@"Connection failed. Refresh before editing.";
            _refreshQueueAfterControls=NO;
            if(controls && !post && fullRefresh){[self request:@"/api/music/spotify/queue" post:NO];return;}
            [self updateButtons];return;
        }
        if(controls) {
            [self clearControls];
            if(B([d objectForKey:@"available"])) {
                _control=[d copy]; _trackKey=[S([d objectForKey:@"track_key"]) copy];
                [_shuffle setTitle:B([d objectForKey:@"shuffle"])?@"Shuffle ON":@"Shuffle OFF" forState:UIControlStateNormal];
                id repeat=[d objectForKey:@"repeat"];
                NSInteger mode=[repeat respondsToSelector:@selector(integerValue)]?[repeat integerValue]:-1;
                [_repeat setTitle:mode==0?@"Repeat OFF":(mode==2?@"Repeat All":(mode==1?@"Repeat One":@"Repeat ?")) forState:UIControlStateNormal];
                _seek.minimumValue=0; _seek.maximumValue=MAX(1,[[d objectForKey:@"duration"] floatValue]); _seek.value=[[d objectForKey:@"position"] floatValue];
                _status.text=post?(B([d objectForKey:@"verified"])?@"Control updated":@"Accepted; state may be delayed"):@"Spotify controls";
            } else _status.text=@"Spotify media controls unavailable";
            _refreshQueueAfterControls=NO;
            if(fullRefresh || post){[self request:@"/api/music/spotify/queue" post:NO];return;}
        }else if(post) {
            if(B([d objectForKey:@"verified"])) {[self request:@"/api/music/spotify/queue" post:NO];return;}
            _status.text=@"Outcome unverified. Refresh before retrying.";
        }else {
            [self clearQueue];
            NSArray *rows=[d objectForKey:@"rows"];
            if(B([d objectForKey:@"available"]) && [rows isKindOfClass:[NSArray class]]) {
                BOOL valid=YES; for(id r in rows)if(![r isKindOfClass:[NSDictionary class]]){valid=NO;break;}
                if(valid){_rows=[rows copy]; _stamp=[S([d objectForKey:@"stamp"]) copy];
                    id supports=[d objectForKey:@"supports"];
                    if([supports isKindOfClass:[NSDictionary class]])_supports=[supports copy];}
                _status.text=[NSString stringWithFormat:@"Spotify ready • %lu visible songs",(unsigned long)[_rows count]];
            }else _status.text=@"Queue offline. Start Spotify extension on PC.";
            [_table reloadData]; [_table setContentOffset:CGPointZero animated:NO];
        }
        [self updateButtons];
    }];
}
- (void)dealloc {
    _table.delegate=nil; _table.dataSource=nil;
    [_rows release]; [_stamp release]; [_trackKey release]; [_pending release]; [_supports release]; [_control release];
    [super dealloc];
}
@end
