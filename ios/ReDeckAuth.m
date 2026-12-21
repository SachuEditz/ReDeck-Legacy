#import "ReDeckAuth.h"
#import <Security/Security.h>

static NSString *cachedKey=nil;
static BOOL loaded=NO;

static NSMutableDictionary *RDQuery(void) {
    return [NSMutableDictionary dictionaryWithObjectsAndKeys:
        (id)kSecClassGenericPassword,(id)kSecClass,
        @"com.pcdeck.redecklegacy43.api",(id)kSecAttrService,
        @"local-pairing",(id)kSecAttrAccount,nil];
}
static NSString *RDNormalize(NSString *input) {
    NSString *s=[[input stringByReplacingOccurrencesOfString:@"-" withString:@""] lowercaseString];
    s=[s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if([s length]!=32)return nil;
    NSCharacterSet *nonhex=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet];
    if([s rangeOfCharacterFromSet:nonhex].location!=NSNotFound)return nil;
    return s;
}
NSString *RDPairingKey(void) {
    if(!loaded){
        loaded=YES;
        NSMutableDictionary *q=RDQuery();
        [q setObject:(id)kCFBooleanTrue forKey:(id)kSecReturnData];
        [q setObject:(id)kSecMatchLimitOne forKey:(id)kSecMatchLimit];
        CFTypeRef result=NULL;
        if(SecItemCopyMatching((CFDictionaryRef)q,&result)==errSecSuccess && result){
            NSString *s=[[[NSString alloc] initWithData:(NSData *)result encoding:NSUTF8StringEncoding] autorelease];
            cachedKey=[RDNormalize(s) copy];
        }
        if(result)CFRelease(result);
    }
    return cachedKey;
}
BOOL RDStorePairingKey(NSString *input) {
    NSString *key=RDNormalize(input);
    if(!key)return NO;
    NSMutableDictionary *q=RDQuery();
    NSData *data=[key dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *changes=[NSDictionary dictionaryWithObject:data forKey:(id)kSecValueData];
    OSStatus status=SecItemUpdate((CFDictionaryRef)q,(CFDictionaryRef)changes);
    if(status==errSecItemNotFound){
        [q setObject:data forKey:(id)kSecValueData];
        [q setObject:(id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly forKey:(id)kSecAttrAccessible];
        status=SecItemAdd((CFDictionaryRef)q,NULL);
    }
    if(status!=errSecSuccess)return NO;
    [cachedKey release];
    cachedKey=[key copy];loaded=YES;
    return YES;
}
void RDApplyAuth(NSMutableURLRequest *request) {
    NSURL *url=request.URL;
    if(![[url scheme] isEqualToString:@"http"] || ![[url host] isEqualToString:@"127.0.0.1"] || ![[url port] isEqualToNumber:@18780])return;
    [request setValue:@"1" forHTTPHeaderField:@"X-Deck"];
    NSString *key=RDPairingKey();
    if(key)[request setValue:key forHTTPHeaderField:@"X-Deck-Pin"];
}
