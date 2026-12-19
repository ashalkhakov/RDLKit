#import <Foundation/Foundation.h>

// Reads a .docx's ZIP (Foundation has none): no encryption, multi-disk or Zip64.
@interface RDLZipArchive : NSObject

+ (instancetype)archiveWithData:(NSData *)data error:(NSError **)error;

// In the order the archive lists them.
@property (nonatomic, readonly, copy) NSArray<NSString *> *entryNames;

// nil if there is no such entry or it could not be inflated.
- (NSData *)dataForEntryNamed:(NSString *)name;

@end
