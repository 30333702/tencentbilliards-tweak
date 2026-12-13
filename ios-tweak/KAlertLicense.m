//
//  KAlertLicense.m
//  离线 KAlert V5 验签与授权判定（Security.framework, RSA-PKCS1v15 + SHA256）
//
#import "KAlertLicense.h"
#import <Security/Security.h>

@implementation KAlertLicense

+ (NSString *)bundledSPKIBase64 {
    return @"MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAmluDYhV3GK2SavrsfjSA/lBw7OzCm2qpXrrnxe9DkVIvyAsOETCQ/"
           @"mDS/rapBY8MH6/FQEueuhlZ7N4/XE1FlYTTLNQK6q18TIZmQnPEPrW18ieOkC+rI+Gshu4dh+JBGN07fnxzfiBIIm9t2bpaZoH0Nv"
           @"H64+FVbnCAvP6QOMJ+P8QQYn1gty0V982reRRdByMfT4P1U228nakNZQOzDb+Hntv9WCDvIPSRcF/Kdbx/9k5p6HM2RbJOO3y+MxvF"
           @"wJbQeng6MXDH+AuCBRlcXBF2K4Xiv8tC6E/Eq6f1K1QB8i/ZXej6xC2ZmKuvh/5a15LWh1eRzB8WZyJJlxLT/wIDAQAB";
}

+ (SecKeyRef)newPublicKey {
    NSData *der = [[NSData alloc] initWithBase64EncodedString:[self bundledSPKIBase64] options:0];
    NSDictionary *attrs = @{
        (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA,
        (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic,
        (__bridge id)kSecAttrKeySizeInBits: @2048,
    };
    CFErrorRef err = NULL;
    SecKeyRef key = SecKeyCreateWithData((__bridge CFDataRef)der, (__bridge CFDictionaryRef)attrs, &err);
    if (err) CFRelease(err);
    return key;
}

+ (BOOL)verifyConfig:(NSDictionary *)config signatureBase64:(NSString *)sigB64 {
    NSMutableDictionary *c = [config mutableCopy];
    [c removeObjectForKey:@"signature"];
    NSData *data = [NSJSONSerialization dataWithJSONObject:c
                                                   options:NSJSONWritingSortedKeys
                                                     error:nil];
    NSData *sig = [[NSData alloc] initWithBase64EncodedString:sigB64 options:0];
    SecKeyRef key = [self newPublicKey];
    if (!key) return NO;
    BOOL ok = SecKeyVerifySignature(key, kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256,
                                    (__bridge CFDataRef)data, (__bridge CFDataRef)sig, NULL);
    CFRelease(key);
    return ok;
}

static NSInteger TBInt(id v) {
    if ([v isKindOfClass:[NSNumber class]]) return [v integerValue];
    if ([v isKindOfClass:[NSString class]]) return [v integerValue];
    return 0;
}

+ (NSDictionary *)evaluateConfig:(NSDictionary *)config
                    minVersion:(NSInteger)minVersion
                      deviceID:(NSString *)deviceID {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSInteger issued = TBInt(config[@"issuedAt"]);
    NSInteger expires = TBInt(config[@"expiresAt"]);
    NSInteger ver = TBInt(config[@"configVersion"]);
    NSMutableArray *checks = [NSMutableArray array];
    [checks addObject:@{@"issued_not_future": @(issued == 0 || issued <= now)}];
    [checks addObject:@{@"not_expired": @(expires == 0 || expires > now)}];
    [checks addObject:@{@"version_ok": @(ver >= minVersion)}];

    NSArray *blacklist = config[@"blacklist"];
    BOOL blacklisted = deviceID && [blacklist containsObject:deviceID];
    [checks addObject:@{@"not_blacklisted": @(!blacklisted)}];

    BOOL authorized = YES;
    for (NSDictionary *c in checks) { if (![c.allValues.firstObject boolValue]) authorized = NO; }

    id fe = config[@"featureEnable"];
    NSDictionary *features = [fe isKindOfClass:[NSDictionary class]] ? fe : @{};
    return @{
        @"authorized": @(authorized),
        @"checks": checks,
        @"configVersion": @(ver),
        @"expiresAt": @(expires),
        @"features": features,
        @"trial": config[@"trialEnable"] ?: @NO,
        @"telegramBinding": config[@"telegramBinding"] ?: [NSNull null],
    };
}

@end
