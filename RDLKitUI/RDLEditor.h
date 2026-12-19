// The one place the model is mutated; each edit registers its inverse on the document's undo manager.
#import <Foundation/Foundation.h>
#import "RDLKit.h"
#import "RDLTablixStructure.h"

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLDocument;
@class RDLItem;
@class RDLDataSet;
@class NSAttributedString;

RDLKITUI_EXPORT NSArray<NSString *> *RDLGroupSettingKeys(void);
RDLKITUI_EXPORT BOOL RDLGroupHasSettings(RDLTablixMember *member, RDLTablixMember *settings);

@interface RDLEditor : NSObject
- (instancetype)initWithDocument:(RDLDocument *)document;
@property (nonatomic, readonly, weak) RDLDocument *document;

+ (CGFloat)gridStep;
+ (CGFloat)snap:(CGFloat)value;

// Coalesces a gesture into one undo step, keeping only the first inverse per property. Re-entrant.
- (void)beginGroup:(NSString *)actionName;
- (void)endGroup;
// Changes made between these are published once at the end: on GNUstep, re-reading every pane per key repeat lagged behind the repeats.
- (void)beginCoalescingChanges;
- (void)endCoalescingChanges;

// --- Property edits -------------------------------------------------------
// Key paths are relative to the object. A no-op assignment is dropped, as AppKit re-sends a field's value on every focus change.
- (void)setValue:(id)value forKeyPath:(NSString *)keyPath ofItem:(RDLItem *)item;
// Renames, following ReportItems! references and ToggleItems. NO for a name RDL refuses or another item has.
- (BOOL)renameItem:(RDLItem *)item to:(NSString *)name;

typedef NS_ENUM(NSInteger, RDLStackingMove) {
  RDLStackingMoveUnspecified = 0,
  RDLStackingMoveToFront,
  RDLStackingMoveForward,
  RDLStackingMoveBackward,
  RDLStackingMoveToBack,
};
// NO when already there or not stacked with anything (a tablix cell's contents).
- (BOOL)moveItem:(RDLItem *)item inStacking:(RDLStackingMove)move;
- (BOOL)canMoveItem:(RDLItem *)item inStacking:(RDLStackingMove)move;
- (void)setValue:(id)value forKeyPath:(NSString *)keyPath ofBandWithKey:(NSString *)bandKey;
// nil or empty: none.
- (void)setBackgroundColor:(NSString *)color ofBandWithKey:(NSString *)bandKey;
// An absent band is written as zero height. NO for the body.
- (BOOL)removePageSectionWithKey:(NSString *)bandKey;
- (void)setReportValue:(id)value forKeyPath:(NSString *)keyPath;

typedef NS_ENUM(NSInteger, RDLAlignEdge) {
  RDLAlignEdgeUnspecified = 0,
  RDLAlignEdgeLeft,
  RDLAlignEdgeHorizontalCenter,
  RDLAlignEdgeRight,
  RDLAlignEdgeTop,
  RDLAlignEdgeVerticalCenter,
  RDLAlignEdgeBottom,
};

typedef NS_ENUM(NSInteger, RDLSizeMatch) {
  RDLSizeMatchUnspecified = 0,
  RDLSizeMatchWidth,
  RDLSizeMatchHeight,
  RDLSizeMatchBoth,
};

typedef NS_ENUM(NSInteger, RDLDistributeAxis) {
  RDLDistributeAxisUnspecified = 0,
  RDLDistributeAxisHorizontal,
  RDLDistributeAxisVertical,
};

// The first item is the one the others follow. NO when too few or already arranged.
// Tablix cell contents cannot be arranged: their place and size are the row's and column's.
- (BOOL)canArrangeItems:(NSArray<RDLItem *> *)items;
- (BOOL)alignItems:(NSArray<RDLItem *> *)items toEdge:(RDLAlignEdge)edge;
- (BOOL)sizeItems:(NSArray<RDLItem *> *)items like:(RDLSizeMatch)match;
- (BOOL)distributeItems:(NSArray<RDLItem *> *)items along:(RDLDistributeAxis)axis;

// --- Geometry -------------------------------------------------------------
// Snapped and clamped.
- (void)moveItem:(RDLItem *)item toLeft:(CGFloat)left top:(CGFloat)top;
- (void)resizeItem:(RDLItem *)item toWidth:(CGFloat)width height:(CGFloat)height;

// --- Page setup -----------------------------------------------------------
// RDL's body Width is the printable width, so page size and margins adjust it.
- (void)setPageWidth:(CGFloat)width height:(CGFloat)height;
- (void)setUniformMargin:(CGFloat)margin;
- (void)setMargin:(CGFloat)margin forEdge:(RDLBoxEdge)edge;
// At least one column.
- (void)setColumns:(NSInteger)columns spacing:(CGFloat)spacing;
// nil or empty: none.
- (void)setPageBackgroundColor:(NSString *)color;

// --- Structure ------------------------------------------------------------
- (void)insertItem:(RDLItem *)item
              into:(NSMutableArray *)container
           bandKey:(NSString *)bandKey
           atIndex:(NSUInteger)index;
- (void)addItem:(RDLItem *)item into:(NSMutableArray *)container bandKey:(NSString *)bandKey;
- (BOOL)removeItem:(RDLItem *)item;
// NO when already there, or when the container is the item itself.
- (BOOL)moveItem:(RDLItem *)item
            into:(NSMutableArray *)container
         bandKey:(NSString *)bandKey
         atIndex:(NSUInteger)index;
// A band's items or a Rectangle's children.
- (NSMutableArray *)containerOfItem:(RDLItem *)item bandKey:(NSString **)outBandKey;

// --- Datasets -------------------------------------------------------------
- (void)addDataSet:(RDLDataSet *)dataSet;
- (void)removeDataSet:(RDLDataSet *)dataSet;
// Undo of a removal; the navigator calls -addDataSet: instead.
- (void)insertDataSet:(RDLDataSet *)dataSet atIndex:(NSUInteger)index;
- (void)setFields:(NSArray *)fields ofDataSet:(RDLDataSet *)dataSet;
- (void)setFilters:(NSArray<RDLFilter *> *)filters ofDataSet:(RDLDataSet *)dataSet;
// Repoints every region naming the dataset in the same step.
- (void)renameDataSet:(RDLDataSet *)dataSet to:(NSString *)name;
// query: a JSONPath, an XPath, or nil for a flat file.
- (void)setQuery:(NSString *)query ofDataSet:(RDLDataSet *)dataSet;
- (BOOL)setOptionsOfDataSet:(RDLDataSet *)dataSet from:(RDLDataSet *)options;
- (void)setProvider:(NSString *)provider
      connectString:(NSString *)connectString
       ofDataSource:(RDLDataSource *)source;
- (void)addDataSource:(RDLDataSource *)source;
- (void)removeDataSource:(RDLDataSource *)source;
- (void)renameDataSource:(RDLDataSource *)source to:(NSString *)name;
- (void)addEmbeddedImage:(RDLEmbeddedImage *)image;
- (void)setEmbeddedImages:(NSArray<RDLEmbeddedImage *> *)images
                 renaming:(NSDictionary<NSString *, NSString *> *)renames;
- (void)addParameter:(RDLParameter *)parameter;
- (void)insertParameter:(RDLParameter *)parameter atIndex:(NSUInteger)index;
- (BOOL)moveParameter:(RDLParameter *)parameter toIndex:(NSUInteger)index;
// Takes its parameter's cell with it.
- (void)removeParameter:(RDLParameter *)parameter;
// A copy is kept; arranging the prompt pane is one undoable step.
- (void)setParameterLayout:(RDLParameterLayout *)layout;
- (void)setValue:(id)value forKeyPath:(NSString *)keyPath ofParameter:(RDLParameter *)parameter;
- (void)setValidValues:(NSArray *)values ofParameter:(RDLParameter *)parameter;
- (void)setValidValues:(NSArray<RDLValue *> *)values
                labels:(NSDictionary<NSString *, RDLValue *> *)labels
           ofParameter:(RDLParameter *)parameter;
- (void)setDataSourceName:(NSString *)name ofDataSet:(RDLDataSet *)dataSet;
// Not undoable (reloading undoes it), but marks the report dirty since it carries the discovered fields.
- (void)setRows:(NSArray *)rows fields:(NSArray *)fields ofDataSet:(RDLDataSet *)dataSet;

// --- Tablix ---------------------------------------------------------------
// Edits change the body and hierarchies in place, so what the designer doesn't show is kept. Indices are the body's.
// NO, recording nothing, when unchanged.
- (BOOL)setAxesOfChart:(RDLChart *)chart from:(RDLChart *)edited;
- (BOOL)setSeriesOfChart:(RDLChart *)chart from:(RDLChart *)edited;
// nil past the corner.
- (RDLTablixCell *)makeCornerCellAtRow:(NSUInteger)row column:(NSUInteger)column ofTablix:(RDLTablix *)tablix;
- (void)setItem:(RDLItem *)item
         inCell:(RDLTablixCell *)cell
       ofTablix:(RDLTablix *)tablix;
- (void)setTablixColumn:(NSUInteger)index width:(CGFloat)width ofTablix:(RDLTablix *)tablix;
- (void)setTablixRow:(NSUInteger)index height:(CGFloat)height ofTablix:(RDLTablix *)tablix;
- (void)insertTablixColumnAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix;
- (BOOL)insertTablixRowAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix;
- (BOOL)removeTablixRowAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix;
- (BOOL)setValue:(id)value forKey:(NSString *)key ofMember:(RDLTablixMember *)member ofTablix:(RDLTablix *)tablix;
- (BOOL)mergeTablixCellAtRow:(NSUInteger)row
                      column:(NSUInteger)column
                       along:(RDLTablixAxis)axis
                    ofTablix:(RDLTablix *)tablix;
- (BOOL)splitTablixCellAtRow:(NSUInteger)row column:(NSUInteger)column ofTablix:(RDLTablix *)tablix;
- (void)removeTablixColumnAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix;
- (void)moveTablixColumnAtIndex:(NSUInteger)from
                        toIndex:(NSUInteger)to
                       ofTablix:(RDLTablix *)tablix;
- (void)toggleGrandTotalOfTablix:(RDLTablix *)tablix;
// After an undo the tablix holds new member objects, looked up again.
- (RDLTablixMember *)addGroupWithExpression:(NSString *)expression
                                  placement:(RDLGroupPlacement)placement
                                   toMember:(RDLTablixMember *)member
                                       axis:(RDLTablixAxis)axis
                                   ofTablix:(RDLTablix *)tablix;
- (BOOL)deleteGroup:(RDLTablixMember *)member
          withLines:(BOOL)withLines
               axis:(RDLTablixAxis)axis
           ofTablix:(RDLTablix *)tablix;
// NO when already there or a group on the way cannot trade places (details, or not nested).
- (BOOL)moveGroup:(RDLTablixMember *)group
          toIndex:(NSUInteger)index
             axis:(RDLTablixAxis)axis
         ofTablix:(RDLTablix *)tablix;
- (RDLTablixMember *)addTotalBesideGroup:(RDLTablixMember *)member
                                   after:(BOOL)after
                                    axis:(RDLTablixAxis)axis
                                ofTablix:(RDLTablix *)tablix;
- (BOOL)setName:(NSString *)name
    expressions:(NSArray<RDLValue *> *)expressions
        filters:(NSArray<RDLFilter *> *)filters
        ofGroup:(RDLTablixMember *)member
           axis:(RDLTablixAxis)axis
       ofTablix:(RDLTablix *)tablix;
// settings supplies the RDLGroupSettingKeys values; nil leaves them. NO when refused or unchanged.
- (BOOL)setName:(NSString *)name
    expressions:(NSArray<RDLValue *> *)expressions
        filters:(NSArray<RDLFilter *> *)filters
       settings:(RDLTablixMember *)settings
        ofGroup:(RDLTablixMember *)member
           axis:(RDLTablixAxis)axis
       ofTablix:(RDLTablix *)tablix;
// edited is a working copy made with +XMLStringForItem:/+itemFromXMLString:. NO when unchanged.
- (BOOL)replaceTablix:(RDLTablix *)tablix withEdited:(RDLTablix *)edited;

// --- Rich text ------------------------------------------------------------
// Plain text clears `paragraphs`.
- (void)setAttributedString:(NSAttributedString *)text ofItem:(RDLItem *)item;
// No-op when unchanged: the value field ends editing on every focus loss, which used to drop rich-text runs.
- (void)setPlainValue:(NSString *)value ofItem:(RDLItem *)item;

// --- The whole report -----------------------------------------------------
// NO with error, changing nothing, when source is not a report. Undo restores the model, not the text.
- (BOOL)replaceReportWithSource:(NSString *)source error:(NSError **)error;

// --- Item transfer (clipboard, duplicate) ---------------------------------
// Hosted in an otherwise empty report so the writer's tablix handling applies; yields a deep copy.
+ (NSString *)XMLStringForItem:(RDLItem *)item;
+ (RDLItem *)itemFromXMLString:(NSString *)xml;
// Renaming a pasted tree is RDLItemFactory's job (+renameTreeUniquely:inReport:).
@end
