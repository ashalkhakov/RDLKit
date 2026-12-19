/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Shared between the layout's parts and no one else.
#import "RDLLayoutEngine.h"
#import "RDLReport.h"
#import "RDLExpression.h"
#import <math.h>
#import "RDLTextAttributes.h"
#import "RDLMarkup.h"
#import "RDLCode.h"
#import "RDLParameterValues.h"
#import "RDLDataProvider.h"

#import "RDLLayoutInternal.h"

@interface RDLTablixCellInst : NSObject
@property (nonatomic, assign) CGFloat xRel;
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, strong) RDLItem *item;
@property (nonatomic, assign) NSInteger rowSpan;
@property (nonatomic, assign) BOOL skip;
@property (nonatomic, assign) BOOL rowHeader;
// Crosstab: the column instance's rows, intersected with the row instance's when evaluating.
@property (nonatomic, copy) NSArray *colRows;
// By group name, so an aggregate naming a column group gets that column's rows.
@property (nonatomic, copy) NSDictionary<NSString *, NSArray *> *colRowsByName;
// A group header cell holds the whole group, not the first row it is attached to.
@property (nonatomic, copy) NSArray *regionRows;
@end

// One page's band of a row too tall for any page: contentTop to contentBottom below the row's top, starting layoutTop below the row's yRel.
@interface RDLRowPiece : NSObject
@property (nonatomic, assign) CGFloat contentTop, contentBottom, layoutTop;
@end

// From the top of the row: where a page may not cut.
@interface RDLLineSpan : NSObject
@property (nonatomic, assign) CGFloat top, bottom;
@end

@interface RDLTablixInst : NSObject
@property (nonatomic, assign) CGFloat yRel;
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, assign) BOOL repeatOnNewPage;
@property (nonatomic, assign) BOOL pageBreakBefore;
@property (nonatomic, assign) BOOL pageBreakAfter;
@property (nonatomic, assign) BOOL resetPageNumber;
@property (nonatomic, copy) NSString *pageName;
// A count rather than a height, so it is measured after the rows have grown.
@property (nonatomic, assign) NSUInteger keepTogetherCount;
// KeepWithGroup After (a header) stays with the next row; Before (a footer) with the previous.
@property (nonatomic, assign) BOOL keepWithNext;
@property (nonatomic, assign) BOOL keepWithPrevious;
@property (nonatomic, strong) NSMutableArray<RDLTablixCellInst *> *cells;
@property (nonatomic, strong) id row;
@property (nonatomic, copy) NSArray *groupRows;
@property (nonatomic, copy) NSDictionary<NSString *, NSArray *> *groupRowsByName;
// 1-based, within its group.
@property (nonatomic, assign) NSInteger rowNumber;
// With its 1-based position among the region's detail rows (the count so far for a non-detail row).
@property (nonatomic, assign) BOOL detail;
@property (nonatomic, assign) NSInteger regionRowNumber;
// Outermost first.
@property (nonatomic, copy) NSArray<NSString *> *activeScopes;
// 0 at the top; -1 when not in a recursive hierarchy.
@property (nonatomic, assign) NSInteger recursionLevel;
@property (nonatomic, copy) NSArray *recursiveRows;
@property (nonatomic, copy) NSArray *regionRows;
// nil outside every group with variables, where the scope's own apply.
@property (nonatomic, copy) NSDictionary<NSString *, id> *variableValues;
// One piece per page, in order; nil for a row on one page.
@property (nonatomic, copy) NSArray<RDLRowPiece *> *pieces;
@end

// Consecutive leaves sharing the same node (pointer identity) merge into one spanning cell.
@interface RDLColHeaderNode : NSObject
@property (nonatomic, strong) RDLItem *item;
@property (nonatomic, assign) CGFloat size;
@property (nonatomic, copy) NSArray *rows; // nil = all rows
@property (nonatomic, copy) NSString *groupName; // nil for a static column
// Decides whether a spanning cell spans each instance of the group or all of them.
@property (nonatomic, assign) NSInteger leafStart, leafCount;
@end

@interface RDLColPlanEntry : NSObject
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, assign) NSUInteger bodyCol;
@property (nonatomic, copy) NSArray *colRows; // nil for static columns
@property (nonatomic, copy) NSArray<RDLColHeaderNode *> *headerChain; // outermost tier first
@end

#pragma mark - Charts

// Keys in first-seen order: the category axis and legend are drawn in it.
@interface RDLChartBuckets : NSObject
@property (nonatomic, strong) NSMutableArray<NSString *> *keys;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray *> *rows;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *labels;
// From the outermost group in.
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray<NSString *> *> *paths;
@end

// Depth first. A row whose parent key is empty or matches nothing is a root rather than dropped; a looping parent chain is broken by visiting each partition once.
@interface RDLRecursiveNode : NSObject
@property (nonatomic, copy) NSArray *rows;
@property (nonatomic, assign) NSInteger level;
// In tree order.
@property (nonatomic, copy) NSArray *subtreeRows;
@end

// In continuous body coordinates: slice n starts at n times the body height.
@interface RDLBodySpot : NSObject
@property (nonatomic, assign) CGFloat top, height;
// What it grew by plus how far a break or KeepTogether moved it, not what it was pushed by.
@property (nonatomic, assign) CGFloat pushesBelow;
// Nothing below it starts above this.
@property (nonatomic, assign) CGFloat breakFloor;
@property (nonatomic, assign) RDLPageBreakLocation pageBreak;
// CanShrink: how much shorter than designed, and how far it moved up as items above shrank.
@property (nonatomic, assign) CGFloat shrink, pull;
@end
@interface RDLTextComparer : NSObject
+ (instancetype)comparerInScope:(RDLEvalScope *)scope;
- (NSComparisonResult)compare:(NSString *)a to:(NSString *)b;
// The same for any two texts that compare the same.
- (NSString *)keyOf:(NSString *)text;
- (BOOL)text:(NSString *)text contains:(NSString *)part;
- (BOOL)ignoresCase;
@end

NSInteger RDLLeafCount(NSArray<RDLTablixMember *> *members);

CGFloat RDLHeaderWidth(NSArray<RDLTablixMember *> *members);

id RDLEvalRow(RDLValue *value, id row, RDLEvalScope *scope);

NSString *RDLAsStr(id v);

BOOL RDLIsHiddenExpr(RDLValue *hidden, RDLEvalScope *scope);

void RDLApplyReportLanguage(RDLEvalScope *scope, RDLReport *report);

RDLStyle *RDLStyleResolvingGeneralAlign(RDLStyle *style, id value);

RDLTextFormatting *RDLFormattingOf(RDLStyle *style, NSString *language);

RDLStyle *RDLResolveStyle(RDLStyle *s, RDLEvalScope *scope);

CGFloat RDLPtToIn(RDLLength *length, CGFloat fallbackPt);

NSArray<RDLLaidOutParagraph *> *RDLEvaluatedParagraphs(RDLTextbox *tb, RDLStyle *style,
                                                       RDLEvalScope *scope, NSString **joined);

CGFloat RDLTextboxFittedHeight(RDLTextbox *item, CGFloat width, RDLEvalScope *scope);

void RDLTextboxLines(RDLTextbox *item, CGFloat width, CGFloat height, RDLEvalScope *scope,
                            void (^line)(CGFloat top, CGFloat bottom));

CGFloat RDLRectangleContentHeight(RDLRectangle *rect, CGFloat top, RDLEvalScope *scope,
                                         CGFloat bodyAvail, NSMapTable<RDLItem *, NSNumber *> **offsets);

NSSize RDLImageNaturalSize(NSData *data);

NSData *RDLImageBytes(RDLImageSource source, RDLValue *value, NSString *declaredType, RDLEvalScope *scope,
                             NSString **mimeType, NSString **name);

NSSize RDLImageBoxSize(RDLImage *image, RDLEvalScope *scope);

CGFloat RDLItemContentHeight(RDLItem *item, CGFloat width, CGFloat top, RDLEvalScope *scope,
                                    CGFloat bodyAvail);

CGFloat RDLPullFromAbove(NSArray<RDLItem *> *ordered, NSUInteger i,
                               CGFloat (^carried)(NSUInteger j));

NSArray<RDLItem *> *RDLItemsByTop(NSArray<RDLItem *> *items);

NSArray *RDLApplyFilters(NSArray *rows, NSArray<RDLFilter *> *filters, RDLEvalScope *scope);

NSArray *RDLApplySort(NSArray *rows, NSArray<RDLSortExpression *> *sorts, RDLEvalScope *scope);

NSString *RDLGroupKeyOf(id value, RDLTextComparer *text);

BOOL RDLIsTrue(id v);

NSDictionary<NSString *, id> *RDLEvaluateVariables(NSArray<RDLVariable *> *variables,
                                                         NSDictionary<NSString *, id> *outer,
                                                         RDLEvalScope *scope);

NSDictionary<NSString *, id> *RDLGroupVariables(RDLTablixMember *m, NSArray *part,
                                                      NSDictionary<NSString *, id> *outer,
                                                      RDLEvalScope *scope);

BOOL RDLIsHiddenInGroup(RDLValue *hidden, NSArray *rows, NSString *groupName,
                               RDLEvalScope *scope);

NSArray<NSArray *> *RDLGroupInstances(RDLTablixMember *m, NSArray *rows, RDLEvalScope *scope);

NSArray *RDLSortParts(NSArray *parts, NSArray<RDLSortExpression *> *sorts, NSString *groupName,
                             RDLEvalScope *scope);

NSArray *RDLIntersectRows(NSArray *rowsA, NSArray *colRows);

NSDictionary<NSString *, NSArray *> *RDLNamedRowsFor(RDLTablixInst *inst,
                                                            RDLTablixCellInst *cell);

NSArray *RDLRegionRowsFor(RDLTablixInst *inst, RDLTablixCellInst *cell);

static const CGFloat RDLPageEpsilon = 0.0001;

NSInteger RDLSliceIndex(CGFloat y, CGFloat bodyAvail);

CGFloat RDLIntoSlice(CGFloat y, CGFloat bodyAvail);

RDLPageBreakLocation RDLEffectiveBreak(RDLPageBreakLocation loc, RDLValue *disabled, id row,
                                              RDLEvalScope *scope);

BOOL RDLBreaksAtStart(RDLPageBreakLocation loc);

BOOL RDLBreaksAtEnd(RDLPageBreakLocation loc);

NSUInteger RDLRepeatedHeaderCount(NSArray<RDLTablixInst *> *insts);

CGFloat RDLRowExtent(RDLTablixInst *inst);

NSArray *RDLApplyPageRules(NSArray<RDLTablixInst *> *insts, CGFloat bodyAvail, CGFloat tablixTop,
                                  RDLEvalScope *scope);

NSArray<RDLTablixInst *> *RDLExpandTablix(RDLTablix *tab, RDLReport *report, RDLEvalScope *scope,
                                                   CGFloat bodyAvail, CGFloat tablixTop);

CGFloat RDLTablixHeight(RDLTablix *item, RDLReport *report, RDLEvalScope *scope, CGFloat bodyAvail,
                                CGFloat tablixTop);

NSMapTable *RDLApplyDataSetFilters(RDLReport *report, RDLEvalScope *scope);

void RDLRestoreDataSetRows(NSMapTable *saved);

RDLEvalScope *RDLSubreportScope(RDLSubreport *sub, RDLEvalScope *outer);

CGFloat RDLSubreportContentHeight(RDLSubreport *sub, RDLEvalScope *outer, CGFloat bodyAvail);

void RDLLayOutChart(RDLChart *chart, RDLLaidOutChart *lc, RDLEvalScope *scope);

// One render: made, asked for its pages once, and let go.
@interface RDLLayoutSession : NSObject
- (instancetype)initWithReport:(RDLReport *)report
                   paramValues:(NSDictionary<NSString *, NSString *> *)params
                   environment:(RDLRenderEnvironment *)environment;
- (NSArray<RDLLaidOutPage *> *)pages;
@end
