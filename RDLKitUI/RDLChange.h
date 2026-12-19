// What changed in a document, so observers refresh only what they must.
#import <Foundation/Foundation.h>
#import "RDLKit.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLItem;

typedef NS_ENUM(NSInteger, RDLChangeScope) {
  // Name, author, page size, margins, band heights.
  RDLChangeScopeReport = 0,
  RDLChangeScopeBand,
  // `item` is set; `keys` names what changed.
  RDLChangeScopeItem,
  // Item lists must rebuild; held item references must be rechecked.
  RDLChangeScopeStructure,
  // Dataset rows/fields or parameter values.
  RDLChangeScopeData
};

// userInfo[RDLChangeKey] is the RDLChange.
RDLKITUI_EXPORT NSString * const RDLDocumentDidChangeNotification;
RDLKITUI_EXPORT NSString * const RDLChangeKey;

@interface RDLChange : NSObject
@property (nonatomic, readonly, assign) RDLChangeScope scope;
// The changed item (Item scope) or the container whose children changed (Structure scope), when known.
@property (nonatomic, readonly, strong) RDLItem *item;
@property (nonatomic, readonly, copy) NSString *bandKey;
// Relative to `item`, e.g. "style.fontFamily". Empty means assume everything changed.
@property (nonatomic, readonly, copy) NSArray<NSString *> *keys;

+ (instancetype)changeWithScope:(RDLChangeScope)scope;
+ (instancetype)reportChange:(NSArray<NSString *> *)keys;
+ (instancetype)bandChange:(NSString *)bandKey keys:(NSArray<NSString *> *)keys;
+ (instancetype)itemChange:(RDLItem *)item
                      keys:(NSArray<NSString *> *)keys
                   bandKey:(NSString *)bandKey;
+ (instancetype)structureChange:(RDLItem *)container bandKey:(NSString *)bandKey;
+ (instancetype)dataChange;

// YES also when `keys` is empty.
- (BOOL)affectsKeyPath:(NSString *)keyPath;
// YES when something may have moved or resized.
- (BOOL)affectsLayout;
@end
