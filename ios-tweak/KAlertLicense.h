//
//  KAlertLicense.h
//  离线 KAlert V5 配置验签 / 授权判定（可选模块）
//  复用 ../deliverables/KAlertAuthVerifier.py 的逻辑，公钥来自逆向 @0x2881cc
//
#import <Foundation/Foundation.h>

@interface KAlertLicense : NSObject

/// 内置 RSA-2048 SPKI 公钥（base64 DER SubjectPublicKeyInfo）
+ (NSString *)bundledSPKIBase64;

/// 离线验签 config5.json（signature 为附加字段，验签时排除）
+ (BOOL)verifyConfig:(NSDictionary *)config signatureBase64:(NSString *)sigB64;

/// 应用授权策略：有效期 / 版本 / 黑名单 / 功能开关
+ (NSDictionary *)evaluateConfig:(NSDictionary *)config
                    minVersion:(NSInteger)minVersion
                      deviceID:(NSString *)deviceID;

@end
