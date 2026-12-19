// What the editor is pointing at; held as references, which survive edits and undo but not a document load.
#import <Foundation/Foundation.h>
#import "RDLPageGeometry.h"
#import "RDLKit.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLItem;
@class RDLReport;
@class RDLDataSet;
@class RDLField;
@class RDLParameter;
@class RDLDataSource;

// One at a time.
typedef NS_ENUM(NSInteger, RDLSelectionScope) {
  RDLSelectionScopeReport = 0,
  RDLSelectionScopeBand,
  RDLSelectionScopeItem,
  RDLSelectionScopeDataSet,
  RDLSelectionScopeDatasetField,
  RDLSelectionScopeDataSource,
  RDLSelectionScopeParameter,
  // An empty cell; a cell with contents is selected through its item.
  RDLSelectionScopeTablixCell
};

RDLKITUI_EXPORT NSString * const RDLSelectionDidChangeNotification;

@interface RDLSelection : NSObject
@property (nonatomic, readonly, assign) RDLSelectionScope scope;
// nil unless scope is RDLSelectionScopeItem. With several selected, the first: the anchor the inspector shows.
@property (nonatomic, readonly, strong) RDLItem *item;
// In selection order; empty unless scope is RDLSelectionScopeItem.
@property (nonatomic, readonly, copy) NSArray<RDLItem *> *items;
// nil unless scope is RDLSelectionScopeDataSet or RDLSelectionScopeDatasetField.
@property (nonatomic, readonly, strong) RDLDataSet *dataSet;
// nil unless scope is RDLSelectionScopeDatasetField.
@property (nonatomic, readonly, strong) RDLField *datasetField;
// nil unless scope is RDLSelectionScopeDataSource.
@property (nonatomic, readonly, strong) RDLDataSource *dataSource;
// nil unless scope is RDLSelectionScopeParameter.
@property (nonatomic, readonly, strong) RDLParameter *parameter;
// Never nil (defaults to "body"): insertion needs somewhere to go.
@property (nonatomic, readonly, copy) NSString *bandKey;

- (void)selectReport;
- (void)selectBandWithKey:(NSString *)bandKey;
- (void)selectItem:(RDLItem *)item inBandWithKey:(NSString *)bandKey;
// The first is the anchor; an empty list selects the band.
- (void)selectItems:(NSArray<RDLItem *> *)items inBandWithKey:(NSString *)bandKey;
- (void)toggleItem:(RDLItem *)item inBandWithKey:(NSString *)bandKey;
- (BOOL)isSelectedItem:(RDLItem *)item;
// nil selects the report.
- (void)selectDataSet:(RDLDataSet *)dataSet;
- (void)selectDatasetField:(RDLField *)field inDataSet:(RDLDataSet *)dataSet;
- (void)selectDataSource:(RDLDataSource *)source;
- (void)selectParameter:(RDLParameter *)parameter;


// An empty cell's tablix.
@property (nonatomic, readonly, strong) RDLTablix *tablix;
@property (nonatomic, readonly, assign) NSInteger cellRow;     // -1 when none
@property (nonatomic, readonly, assign) NSInteger cellColumn;  // -1 when none
- (void)selectCellOfTablix:(RDLTablix *)tablix
                       row:(NSInteger)row
                    column:(NSInteger)column
             inBandWithKey:(NSString *)bandKey;

// Falls back to its band.
- (void)itemWasRemoved:(RDLItem *)item;
// After open or revert replaced the report.
- (void)reset;
// Drops an item selection no longer reachable in `report`.
- (void)validateAgainstReport:(RDLReport *)report;
@end
