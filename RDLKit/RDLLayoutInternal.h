/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What the layout's parts -- the session, the text comparer, resolving,
// measuring, row shaping, tablix expansion and charts -- share with each
// other and no one else.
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
// Crosstab: when a dynamic column group produced this cell, the data rows
// belonging to the column instance. Evaluation intersects them with the
// row instance's rows.
@property (nonatomic, copy) NSArray *colRows;
// The rows of each column group enclosing this cell, by group name, so an
// aggregate that names a column group gets that column's rows.
@property (nonatomic, copy) NSDictionary<NSString *, NSArray *> *colRowsByName;
// What a data region in this cell reads when it is not the row's own: a group
// header cell holds the whole group, not the first row it is attached to.
@property (nonatomic, copy) NSArray *regionRows;
@end

// One page's part of a row too tall for any page: the band of the row's own
// content it shows, from contentTop to contentBottom below the row's top, and
// where in the tablix that band starts, layoutTop below the row's yRel.
@interface RDLRowPiece : NSObject
@property (nonatomic, assign) CGFloat contentTop, contentBottom, layoutTop;
@end

// One line of a row's text, from the top of the row: where a page may not cut.
@interface RDLLineSpan : NSObject
@property (nonatomic, assign) CGFloat top, bottom;
@end

@interface RDLTablixInst : NSObject
@property (nonatomic, assign) CGFloat yRel;
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, assign) BOOL repeatOnNewPage;
@property (nonatomic, assign) BOOL pageBreakBefore;
// The row that ends a group instance breaking at its end: what follows it
// starts a page.
@property (nonatomic, assign) BOOL pageBreakAfter;
@property (nonatomic, assign) BOOL resetPageNumber;
@property (nonatomic, copy) NSString *pageName;
// KeepTogether on a group or the tablix: this row and the ones after it, this
// many in all, go on one page when they fit on one. A count rather than a
// height, so it is measured after the rows have grown.
@property (nonatomic, assign) NSUInteger keepTogetherCount;
// KeepWithGroup: a static row that stays on the page of the row after it
// (After, as a header does) or of the row before it (Before, as a footer does).
@property (nonatomic, assign) BOOL keepWithNext;
@property (nonatomic, assign) BOOL keepWithPrevious;
@property (nonatomic, strong) NSMutableArray<RDLTablixCellInst *> *cells;
@property (nonatomic, strong) id row;
@property (nonatomic, copy) NSArray *groupRows;
// Every enclosing row group's rows, by name, for aggregates that name one.
@property (nonatomic, copy) NSDictionary<NSString *, NSArray *> *groupRowsByName;
// 1-based position of this row within its group, for RowNumber().
@property (nonatomic, assign) NSInteger rowNumber;
// Whether this is a detail row, and its 1-based position among all the data
// region's detail rows as shown -- the count so far, for a row that is not one
// -- for RowNumber of the region's dataset.
@property (nonatomic, assign) BOOL detail;
@property (nonatomic, assign) NSInteger regionRowNumber;
// The scopes enclosing this row, outermost first, for InScope() and Level().
@property (nonatomic, copy) NSArray<NSString *> *activeScopes;
// Depth within a recursive hierarchy, 0 at the top; -1 when not in one. What
// Level() reports there, and what a report indents by.
@property (nonatomic, assign) NSInteger recursionLevel;
// This node's own rows plus every descendant's, for a Recursive aggregate.
@property (nonatomic, copy) NSArray *recursiveRows;
// What a data region nested in this row's cells reads: the detail row alone,
// or the rows of the group a static row belongs to.
@property (nonatomic, copy) NSArray *regionRows;
// The Variables in scope in this row: its groups' instances', and the report's.
// nil outside every group with variables, where the scope's own apply.
@property (nonatomic, copy) NSDictionary<NSString *, id> *variableValues;
// A row split across pages, a piece a page, in order; nil for a row on one page.
@property (nonatomic, copy) NSArray<RDLRowPiece *> *pieces;
@end

// One rendered column of the tablix body. For dynamic (crosstab) column
// groups the same body column repeats once per distinct group instance.
// One tier of a column-group header above a plan leaf. Consecutive leaves
// sharing the same node (pointer identity) are merged into one spanning cell.
@interface RDLColHeaderNode : NSObject
@property (nonatomic, strong) RDLItem *item;
@property (nonatomic, assign) CGFloat size;
@property (nonatomic, copy) NSArray *rows; // group-instance rows; nil = all rows
@property (nonatomic, copy) NSString *groupName; // nil for a static column
// The body columns this member's leaves occupy: what decides whether a cell
// spanning columns spans each instance of the group or all of them.
@property (nonatomic, assign) NSInteger leafStart, leafCount;
@end

@interface RDLColPlanEntry : NSObject
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, assign) NSUInteger bodyCol;
@property (nonatomic, copy) NSArray *colRows; // nil for static columns
@property (nonatomic, copy) NSArray<RDLColHeaderNode *> *headerChain; // outermost tier first
@end

#pragma mark - Charts

// Rows grouped by a chart hierarchy: the distinct keys in the order they were
// first seen, plus the rows behind each. Order matters -- it is what the
// category axis and the legend are drawn in.
@interface RDLChartBuckets : NSObject
@property (nonatomic, strong) NSMutableArray<NSString *> *keys;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray *> *rows;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *labels;
// Each bucket's labels from its outermost group in.
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray<NSString *> *> *paths;
@end

// A recursive group's partitions, depth first.
//
// Group/Parent turns a flat set of rows into a hierarchy: a row's Parent
// expression names the group key of the row above it. So the partitions are
// linked by key, walked from the roots, and each one is reported with its
// depth -- what Level() answers inside the group.
//
// Two cases a real dataset always contains, both handled by treating the node
// as a root rather than by dropping it: a row whose parent key is empty (the
// top of the tree), and one whose parent key matches nothing (an orphan,
// usually a filtered-out parent). Losing rows silently would be the worse
// failure. A parent chain that loops is broken by visiting each partition once.
@interface RDLRecursiveNode : NSObject
@property (nonatomic, copy) NSArray *rows;
@property (nonatomic, assign) NSInteger level;
// The node's own rows and all of its descendants', in tree order.
@property (nonatomic, copy) NSArray *subtreeRows;
@end

// Where a body item lands, in continuous body coordinates (slice n starts at
// n times the body height), once everything above it has grown and moved.
@interface RDLBodySpot : NSObject
@property (nonatomic, assign) CGFloat top, height;
// How far this item pushes the items below it: what it grew by plus how far a
// page break or KeepTogether moved it. Not what it was pushed by itself --
// the items below are pushed by that directly.
@property (nonatomic, assign) CGFloat pushesBelow;
// A break at the end of this item: nothing below it starts above this.
@property (nonatomic, assign) CGFloat breakFloor;
@property (nonatomic, assign) RDLPageBreakLocation pageBreak;
// CanShrink: how much shorter than its design height the item came out, and
// how far it moved up because what was above it shrank.
@property (nonatomic, assign) CGFloat shrink, pull;
@end
@interface RDLTextComparer : NSObject
+ (instancetype)comparerInScope:(RDLEvalScope *)scope;
- (NSComparisonResult)compare:(NSString *)a to:(NSString *)b;
// The text a group is keyed on: the same for any two texts that compare the same.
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

// One render of one report into pages: what it was asked for, what it works
// out before the first page (the parameters, the variables, where each body
// item lands, each tablix's rows) and the pages it lays out from them. Made
// for one render, asked for its pages once, and let go.
@interface RDLLayoutSession : NSObject
- (instancetype)initWithReport:(RDLReport *)report
                   paramValues:(NSDictionary<NSString *, NSString *> *)params
                   environment:(RDLRenderEnvironment *)environment;
- (NSArray<RDLLaidOutPage *> *)pages;
@end
