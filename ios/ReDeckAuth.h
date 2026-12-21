#import <Foundation/Foundation.h>

// Only use on fixed local requests. A missing credential never authorizes controls.
NSString *RDPairingKey(void);
BOOL RDStorePairingKey(NSString *input);
void RDApplyAuth(NSMutableURLRequest *request);
