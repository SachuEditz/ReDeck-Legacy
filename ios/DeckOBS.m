#import "ReDeckAuth.h"
#import "DeckOBS.h"
#import <QuartzCore/QuartzCore.h>
#import "ReDeckTheme.h"

#define OBSBG RD_BG
#define OBSPANEL RD_PANEL
#define OBSACCENT RD_ACCENT
#define OBSMUTED RD_MUTED
#define OBSRED [UIColor colorWithRed:0.67 green:0.16 blue:0.25 alpha:1]
static NSString *PCOBSString(id x) { return [x isKindOfClass:[NSString class]]?x:@""; }
static BOOL PCOBSBool(id x) { return [x respondsToSelector:@selector(boolValue)] && [x boolValue]; }
static NSString *PCOBSEscape(NSString *s) {
    NSMutableString *r=[NSMutableString string];
    const unsigned char *p=(const unsigned char *)[s UTF8String];
    for(;p && *p;p++)[r appendFormat:@"%%%02X",(unsigned int)*p];
    return r;
}
static UIFont *PCOBSFont(CGFloat size,BOOL bold) {
    UIFont *f=[UIFont fontWithName:bold?@"AvenirNext-DemiBold":@"AvenirNext-Medium" size:size];
    return f?f:(bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size]);
}
@interface DeckOBS ()
- (BOOL)active;
- (void)tick:(NSTimer *)timer;
- (void)request:(NSString *)path post:(BOOL)post;
- (void)loadRows;
- (void)render;
- (void)replaceRows:(NSArray *)rows;
- (void)filterRows;
- (void)confirmPath:(NSString *)path title:(NSString *)title;
@end
@implementation DeckOBS
- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor=OBSPANEL; RDCard(b,8);
    b.titleLabel.font=PCOBSFont(12,YES); b.titleLabel.adjustsFontSizeToFitWidth=YES;
    [b setTitle:title forState:UIControlStateNormal]; [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [b setTitleColor:OBSMUTED forState:UIControlStateDisabled];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside]; [self addSubview:b]; return b;
}
- (UILabel *)label:(CGFloat)size bold:(BOOL)bold color:(UIColor *)color {
    UILabel *l=[[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor=[UIColor clearColor]; l.textColor=color; l.font=PCOBSFont(size,bold);
    l.numberOfLines=2; l.adjustsFontSizeToFitWidth=YES;
    [self addSubview:l]; return l;
}
- (id)initWithFrame:(CGRect)frame target:(id)target action:(SEL)action {
    if((self=[super initWithFrame:frame])){
        _backTarget=target; _backAction=action; self.backgroundColor=OBSBG; self.clipsToBounds=YES;
        _back=[self button:@"Back" action:@selector(back)];
        _refresh=[self button:@"Refresh" action:@selector(refresh)];
        _heading=[self label:19 bold:YES color:[UIColor whiteColor]]; _heading.text=@"OBS Studio"; _heading.textAlignment=NSTextAlignmentCenter;
        _status=[self label:12 bold:YES color:OBSACCENT];
        _stats=[self label:12 bold:NO color:OBSMUTED]; _stats.numberOfLines=3;
        _live=[self button:@"Start stream" action:@selector(streamTap)];
        _record=[self button:@"Record" action:@selector(recordTap)];
        _replay=[self button:@"Replay buffer" action:@selector(replayTap)];
        _save=[self button:@"Save replay" action:@selector(saveTap)];
        _tabs=[[[UISegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:@"Scenes",@"Audio",@"Sources",@"Hotkeys",nil]] autorelease];
        _tabs.segmentedControlStyle=UISegmentedControlStyleBar; _tabs.tintColor=RD_BORDER; _tabs.selectedSegmentIndex=0;
        [_tabs addTarget:self action:@selector(tabChanged:) forControlEvents:UIControlEventValueChanged]; [self addSubview:_tabs];
        _search=[[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
        _search.borderStyle=UITextBorderStyleRoundedRect; _search.placeholder=@"Find OBS hotkey";
        _search.font=PCOBSFont(13,NO); _search.clearButtonMode=UITextFieldViewModeWhileEditing;
        _search.autocorrectionType=UITextAutocorrectionTypeNo; _search.autocapitalizationType=UITextAutocapitalizationTypeNone;
        _search.returnKeyType=UIReturnKeyDone; _search.delegate=self;
        [_search addTarget:self action:@selector(searchChanged:) forControlEvents:UIControlEventEditingChanged]; [self addSubview:_search];
        _table=[[[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain] autorelease];
        _table.backgroundColor=OBSBG; _table.separatorColor=OBSPANEL;
        _table.dataSource=self; _table.delegate=self; _table.rowHeight=43;
        [self addSubview:_table]; [self render];
    } return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    BOOL wide=w>h;
    _back.frame=CGRectMake(9,5,64,30); _refresh.frame=CGRectMake(w-79,5,70,30);
    _heading.frame=CGRectMake(79,5,MAX(1,w-158),30);
    CGFloat tx=9,ty=0,tw=w-18;
    if(wide){
        CGFloat side=MAX(148,MIN(180,w*.36));
        _status.frame=CGRectMake(10,39,side-20,31); _stats.frame=CGRectMake(10,72,side-20,52);
        CGFloat bh=MAX(24,MIN(34,(h-150)/4));
        _live.frame=CGRectMake(10,130,side-20,bh); _record.frame=CGRectMake(10,135+bh,side-20,bh);
        _replay.frame=CGRectMake(10,140+2*bh,side-20,bh); _save.frame=CGRectMake(10,145+3*bh,side-20,bh);
        tx=side; ty=40; tw=w-side-9;
    }else{
        _status.frame=CGRectMake(12,39,w-24,26); _stats.frame=CGRectMake(12,65,w-24,35);
        CGFloat bw=(w-26)/2;
        _live.frame=CGRectMake(10,105,bw,37); _record.frame=CGRectMake(16+bw,105,bw,37);
        _replay.frame=CGRectMake(10,147,bw,37); _save.frame=CGRectMake(16+bw,147,bw,37);
        ty=191;
    }
    _tabs.frame=CGRectMake(tx,ty,tw,32); ty+=36;
    _search.hidden=_tab!=3;
    _search.frame=CGRectMake(tx,ty,tw,31); if(!_search.hidden)ty+=35;
    _table.frame=CGRectMake(tx,ty,MAX(1,tw),MAX(1,h-ty-5));
}
- (BOOL)active {
    return !self.hidden && self.window!=nil && [UIApplication sharedApplication].applicationState==UIApplicationStateActive;
}
- (void)open {
    self.hidden=NO; _generation++; _busy=NO; _posting=NO; _ready=NO; _tab=0; _tabs.selectedSegmentIndex=0;
    _due=0; _loadList=YES; _search.text=@"";
    [_state release]; _state=nil; [_sourceScene release]; _sourceScene=nil;
    [self replaceRows:nil]; [self render]; _status.text=@"Connecting to OBS…";
    if(!_timer)_timer=[[NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(tick:) userInfo:nil repeats:YES] retain];
    [self setNeedsLayout]; [self tick:nil];
}
- (void)close {
    self.hidden=YES; _generation++; _busy=NO; _posting=NO; _ready=NO;
    [_timer invalidate]; [_timer release]; _timer=nil; [_search resignFirstResponder];
    if(_alert){_alert.delegate=nil; [_alert dismissWithClickedButtonIndex:0 animated:NO]; [_alert release]; _alert=nil;}
    [_pending release]; _pending=nil; [_state release]; _state=nil;
    [_sourceScene release]; _sourceScene=nil; [self replaceRows:nil];
}
- (void)back { [_backTarget performSelector:_backAction]; }
- (void)refresh { if(!_busy){_due=0; _loadList=YES; [self tick:nil];} }
- (void)tick:(NSTimer *)timer {
    if(![self active] || _busy || _alert || _search.isFirstResponder)return;
    if([NSDate timeIntervalSinceReferenceDate]>=_due){
        _due=[NSDate timeIntervalSinceReferenceDate]+3;
        // Periodically refresh sources and audio, but keep the 145-row hotkey list stable.
        if(_tab==1 || _tab==2)_loadList=YES;
        [self request:@"/api/obs" post:NO];
    }
}
- (void)render {
    NSDictionary *s=[_state objectForKey:@"stream"], *r=[_state objectForKey:@"record"], *b=[_state objectForKey:@"replay"];
    BOOL live=PCOBSBool([s objectForKey:@"active"]), rec=PCOBSBool([r objectForKey:@"active"]), replay=PCOBSBool([b objectForKey:@"active"]);
    [_live setTitle:live?@"Stop stream":@"Start stream" forState:UIControlStateNormal];
    [_record setTitle:rec?@"Stop recording":@"Record" forState:UIControlStateNormal];
    [_replay setTitle:replay?@"Stop replay":@"Replay buffer" forState:UIControlStateNormal];
    _live.backgroundColor=live?OBSRED:OBSPANEL; _record.backgroundColor=rec?OBSRED:OBSPANEL;
    _replay.backgroundColor=replay?[UIColor colorWithRed:0.12 green:0.36 blue:0.32 alpha:1]:OBSPANEL;
    _live.enabled=_record.enabled=_replay.enabled=_ready && !_posting && !_alert;
    _save.enabled=_ready && !_posting && !_alert && replay;
    _refresh.enabled=!_posting && !_alert; _table.allowsSelection=_ready && !_posting && !_alert;
    _tabs.enabled=!_posting && !_alert;
    if(!_ready){_status.textColor=RD_AMBER;_stats.text=@"OBS offline";return;}
    NSDictionary *stats=[_state objectForKey:@"stats"];
    _stats.text=[NSString stringWithFormat:@"%.0f FPS  •  CPU %.1f%%\nRAM %.0f MB  •  Lag %@",[[stats objectForKey:@"activeFps"] doubleValue],[[stats objectForKey:@"cpuUsage"] doubleValue],[[stats objectForKey:@"memoryUsage"] doubleValue],[stats objectForKey:@"renderSkippedFrames"]?:@0];
    _status.textColor=(live||rec)?RD_ACCENT:RD_GREEN;
    _status.text=[NSString stringWithFormat:@"%@  •  %@",live?@"LIVE":rec?@"REC":@"READY",PCOBSString([_state objectForKey:@"scene"])];
}
- (void)replaceRows:(NSArray *)rows {
    if(![rows isKindOfClass:[NSArray class]])rows=[NSArray array];
    if([_rows isEqualToArray:rows])return;
    [_rows release]; _rows=[rows copy]; [self filterRows];
}
- (void)filterRows {
    NSString *q=_tab==3?_search.text:@"";
    NSMutableArray *f=[NSMutableArray array];
    for(id r in _rows){
        if(![q length] || ([r isKindOfClass:[NSString class]] && [r rangeOfString:q options:NSCaseInsensitiveSearch].location!=NSNotFound))[f addObject:r];
    }
    [_filtered release]; _filtered=[f copy]; [_table reloadData];
}
- (void)searchChanged:(UITextField *)field { [self filterRows]; }
- (BOOL)textFieldShouldReturn:(UITextField *)field { [field resignFirstResponder]; return YES; }
- (void)tabChanged:(UISegmentedControl *)sender {
    if(_busy){sender.selectedSegmentIndex=_tab;return;}
    _tab=sender.selectedSegmentIndex; [_search resignFirstResponder]; _search.text=@"";
    [self replaceRows:nil]; [self setNeedsLayout]; _loadList=YES; _due=0;
    if(_ready){[self loadRows];}else [self tick:nil];
}
- (void)loadRows {
    _loadList=NO;
    if(_tab==0){[self replaceRows:[_state objectForKey:@"scenes"]];return;}
    if(_tab==1)[self request:@"/api/obs/audio" post:NO];
    else if(_tab==2)[self request:@"/api/obs/sources" post:NO];
    else [self request:@"/api/obs/hotkeys" post:NO];
}
- (void)request:(NSString *)path post:(BOOL)post {
    if(_busy || ![self active])return;
    _busy=YES; _posting=post; NSUInteger generation=_generation; if(post)[self render];
    NSMutableURLRequest *req=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"http://127.0.0.1:18780" stringByAppendingString:path]] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
    RDApplyAuth(req); [req setHTTPMethod:post?@"POST":@"GET"];
    if(post)[req setHTTPBody:[NSData data]];
    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response,NSData *data,NSError *error){
        if(generation!=_generation)return;
        _busy=NO; _posting=NO;
        if(![self active])return;
        NSInteger code=[response isKindOfClass:[NSHTTPURLResponse class]]?[(NSHTTPURLResponse *)response statusCode]:0;
        id d=(data && [data length]<1000000)?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        BOOL valid=!error && code==200 && [d isKindOfClass:[NSDictionary class]];
        if(!valid || (post?!PCOBSBool([d objectForKey:@"ok"]):!PCOBSBool([d objectForKey:@"available"]))){
            _ready=NO; [self replaceRows:nil]; [self render];
            _status.textColor=RD_AMBER;_status.text=post?@"Command not verified — refresh":@"OBS disconnected — refresh";
            _due=[NSDate timeIntervalSinceReferenceDate]+5; _loadList=YES; return;
        }
        if(post){
            _loadList=YES; _due=0;
            if([d objectForKey:@"verified"] && !PCOBSBool([d objectForKey:@"verified"])){
                _status.textColor=RD_AMBER;_status.text=@"State not verified — refreshing";
            }
            [self tick:nil]; return;
        }
        if([path isEqualToString:@"/api/obs"]){
            BOOL sceneChanged=![[d objectForKey:@"scene"] isEqual:[_state objectForKey:@"scene"]];
            [_state release]; _state=[d copy]; _ready=YES;
            [self render];
            if(_tab==0){
                BOOL same=[_rows isEqualToArray:[d objectForKey:@"scenes"]];
                [self replaceRows:[d objectForKey:@"scenes"]];
                if(same && sceneChanged)[_table reloadData];
            }
            else if(_loadList)[self loadRows];
        }else if([path isEqualToString:@"/api/obs/audio"]){[self replaceRows:[d objectForKey:@"inputs"]];}
        else if([path isEqualToString:@"/api/obs/sources"]){
            [_sourceScene release]; _sourceScene=[PCOBSString([d objectForKey:@"scene"]) copy];
            [self replaceRows:[d objectForKey:@"sources"]];
        }else if([path isEqualToString:@"/api/obs/hotkeys"]){[self replaceRows:[d objectForKey:@"hotkeys"]];}
        [self render];
    }];
}
- (void)confirmPath:(NSString *)path title:(NSString *)title {
    if(!_ready || _busy || _alert)return;
    [_search resignFirstResponder];
    [_pending release]; _pending=[path copy];
    _alert=[[UIAlertView alloc] initWithTitle:title message:@"Send this command to OBS?" delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:@"Confirm",nil];
    [self render]; [_alert show];
}
- (void)alertView:(UIAlertView *)alert clickedButtonAtIndex:(NSInteger)index {
    if(alert!=_alert)return;
    NSString *path=[[_pending retain] autorelease]; BOOL ok=index!=alert.cancelButtonIndex;
    [_pending release]; _pending=nil; [_alert release]; _alert=nil;
    [self render]; if(ok && [self active] && _ready)[self request:path post:YES];
}
- (void)output:(NSString *)key label:(NSString *)label {
    if(!_ready || _busy)return;
    BOOL enabled=!PCOBSBool([[_state objectForKey:key] objectForKey:@"active"]);
    [self confirmPath:[NSString stringWithFormat:@"/api/obs?action=%@&enabled=%d&confirm=1",key,enabled] title:[NSString stringWithFormat:@"%@ %@?",enabled?@"Start":@"Stop",label]];
}
- (void)streamTap { [self output:@"stream" label:@"stream"]; }
- (void)recordTap { [self output:@"record" label:@"recording"]; }
- (void)replayTap { [self output:@"replay" label:@"replay buffer"]; }
- (void)saveTap { if(_save.enabled)[self request:@"/api/obs?action=save_replay" post:YES]; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return [_filtered count]; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)index {
    static NSString *ident=@"PCOBSRow";
    UITableViewCell *c=[table dequeueReusableCellWithIdentifier:ident];
    if(!c)c=[[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:ident] autorelease];
    c.backgroundColor=OBSPANEL; c.textLabel.font=PCOBSFont(14,YES); c.textLabel.textColor=[UIColor whiteColor];
    c.detailTextLabel.font=PCOBSFont(11,NO); c.detailTextLabel.textColor=OBSMUTED;
    c.accessoryType=UITableViewCellAccessoryNone; c.textLabel.text=@""; c.detailTextLabel.text=@"";
    id r=[_filtered objectAtIndex:index.row];
    if(_tab==0 || _tab==3){
        c.textLabel.text=PCOBSString(r);
        if(_tab==0 && [r isEqual:[_state objectForKey:@"scene"]]){c.textLabel.textColor=OBSACCENT;c.detailTextLabel.text=@"Active";c.accessoryType=UITableViewCellAccessoryCheckmark;}
        if(_tab==3)c.detailTextLabel.text=@"Tap to confirm";
    }else if([r isKindOfClass:[NSDictionary class]]){
        c.textLabel.text=PCOBSString([r objectForKey:@"name"]);
        BOOL good=_tab==1?!PCOBSBool([r objectForKey:@"muted"]):PCOBSBool([r objectForKey:@"enabled"]);
        c.detailTextLabel.text=_tab==1?(good?@"Unmuted":@"Muted"):(good?@"Visible":@"Hidden");
        c.textLabel.textColor=good?OBSACCENT:OBSMUTED;
        c.accessoryType=good?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
    }
    return c;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)index {
    [table deselectRowAtIndexPath:index animated:YES];
    if(!_ready || _busy || _alert || index.row>=(NSInteger)[_filtered count])return;
    id r=[_filtered objectAtIndex:index.row];
    if(_tab==0){
        if([r isEqual:[_state objectForKey:@"scene"]])return;
        [self request:[NSString stringWithFormat:@"/api/obs?action=scene&name=%@",PCOBSEscape(PCOBSString(r))] post:YES];
    }else if(_tab==1){
        [self request:[NSString stringWithFormat:@"/api/obs/audio?action=mute&name=%@&muted=%d",PCOBSEscape(PCOBSString([r objectForKey:@"name"])),!PCOBSBool([r objectForKey:@"muted"])] post:YES];
    }else if(_tab==2){
        [self request:[NSString stringWithFormat:@"/api/obs/sources?action=enabled&scene=%@&id=%ld&name=%@&enabled=%d",PCOBSEscape(_sourceScene),(long)[[r objectForKey:@"id"] integerValue],PCOBSEscape(PCOBSString([r objectForKey:@"name"])),!PCOBSBool([r objectForKey:@"enabled"])] post:YES];
    }else {
        [self confirmPath:[NSString stringWithFormat:@"/api/obs/hotkeys?action=trigger&name=%@&confirm=1",PCOBSEscape(PCOBSString(r))] title:PCOBSString(r)];
    }
}
- (void)dealloc {
    [_timer invalidate]; [_timer release]; _alert.delegate=nil; [_alert release]; [_pending release];
    [_state release]; [_rows release]; [_filtered release]; [_sourceScene release]; [super dealloc];
}
@end
