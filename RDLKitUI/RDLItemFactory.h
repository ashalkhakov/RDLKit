// Insertion policy, insertion location and new-item defaults.
#import <Foundation/Foundation.h>
#import "RDLKit.h"

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLItem;
@class RDLReport;
@class RDLSelection;

// List is a Tablix made as Report Builder makes one: one cell holding a rectangle, repeated per row.
typedef NS_ENUM(NSInteger, RDLItemKind) {
  RDLItemKindUnspecified = 0,
  RDLItemKindTextbox,
  RDLItemKindLine,
  RDLItemKindRectangle,
  RDLItemKindImage,
  RDLItemKindTablix,
  RDLItemKindList,
  RDLItemKindChart,
  RDLItemKindSubreport,
  RDLItemKindBarcode,
};

RDLKITUI_EXPORT NSString *RDLTitleOfItemKind(RDLItemKind kind);

@interface RDLInsertionPoint : NSObject
@property (nonatomic, readonly, copy) NSString *bandKey;
// MS-RDL's CellContents holds at most one item, so inserting into a full cell wraps both in a Rectangle.
@property (nonatomic, readonly, strong) RDLTablixCell *cell;
@property (nonatomic, readonly, strong) RDLTablix *cellTablix;
// -1 unless the point is a corner position with no cell yet; then `cell` is nil and is made on insertion.
@property (nonatomic, readonly, assign) NSInteger cornerRow;
@property (nonatomic, readonly, assign) NSInteger cornerColumn;
// nil inserts at band level.
@property (nonatomic, readonly, strong) RDLItem *container;
@property (nonatomic, readonly, strong) RDLItem *sibling;
// Never nil for a well-formed report.
@property (nonatomic, readonly, strong) NSMutableArray *items;
- (NSString *)localizedDescription;
@end

@interface RDLItemFactory : NSObject

+ (RDLInsertionPoint *)insertionPointInReport:(RDLReport *)report
                                    selection:(RDLSelection *)selection;

+ (NSArray<NSNumber *> *)elementKindsAllowedAt:(RDLInsertionPoint *)point;
+ (BOOL)kind:(RDLItemKind)kind isAllowedAt:(RDLInsertionPoint *)point;

+ (RDLItem *)itemOfKind:(RDLItemKind)kind
                 atPoint:(RDLInsertionPoint *)point
                inReport:(RDLReport *)report;

// For items built other ways too (e.g. dragged bindings), so defaults don't drift.
+ (void)applyDefaultsTo:(RDLItem *)item report:(RDLReport *)report;
// Written explicitly, as Report Builder does: RDL has no padding default and SSRS reads absent as none.
+ (void)applyTextboxPaddingTo:(RDLItem *)item;

+ (NSString *)titleForBandKey:(NSString *)bandKey;
@end
