// Where things are on the page, in model space (points at 100%); the canvas applies the zoom as a view transform.
#import <Foundation/Foundation.h>
#import "RDLKit.h"
#import "RDLTablixStructure.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLBand;
@class RDLItem;
@class RDLReport;


// Drag handle kinds, as returned by -itemAtPoint:.
RDLKITUI_EXPORT NSString * const RDLHandleMove;
// Not a handle: the marquee drawn across bare paper.
RDLKITUI_EXPORT NSString * const RDLDragMarquee;
RDLKITUI_EXPORT NSRect RDLRectBetween(NSPoint a, NSPoint b);
// An item in a tablix cell: selectable, not movable; MS-RDL ignores Top/Left/Height/Width in CellContents.
RDLKITUI_EXPORT NSString * const RDLHandleCell;
RDLKITUI_EXPORT NSString * const RDLHandleNorthWest;
RDLKITUI_EXPORT NSString * const RDLHandleNorth;
RDLKITUI_EXPORT NSString * const RDLHandleNorthEast;
RDLKITUI_EXPORT NSString * const RDLHandleWest;
RDLKITUI_EXPORT NSString * const RDLHandleEast;
RDLKITUI_EXPORT NSString * const RDLHandleSouthWest;
RDLKITUI_EXPORT NSString * const RDLHandleSouth;
RDLKITUI_EXPORT NSString * const RDLHandleSouthEast;
// Corners first, so a corner wins hit-testing over the sides it touches.
RDLKITUI_EXPORT NSArray<NSString *> *RDLHandleKinds(void);
RDLKITUI_EXPORT NSRect RDLHandleRectOfKind(NSString *kind, NSRect rect);
// `least` is in the rect's own units.
RDLKITUI_EXPORT NSRect RDLRectResizedByHandle(NSRect rect, NSString *kind, NSSize delta, CGFloat least);

@interface RDLBandFrame : NSObject
@property (nonatomic, readonly, copy) NSString *bandKey;
@property (nonatomic, readonly, strong) RDLBand *band;
// Inside the page margins.
@property (nonatomic, readonly, assign) NSRect frame;
// How far the band's name may run down the margin, from RDLBandLabelInset below its top, so it
// stays beside its own band; 0 when the band is too short for a readable name.
- (CGFloat)labelLength;
@end

RDLKITUI_EXPORT const CGFloat RDLBandLabelInset;

@interface RDLPageGeometry : NSObject
// `origin` is where the paper's top-left sits in the view.
+ (instancetype)geometryForReport:(RDLReport *)report paperOrigin:(NSPoint)origin;
// The only tablix whose cells are hit-tested; any other is a single object.
@property (nonatomic, strong) RDLTablix *engagedTablix;
// Only this item's grips are hit-tested, so unseen grips don't steal clicks.
@property (nonatomic, strong) RDLItem *itemWithHandles;
@property (nonatomic, readonly, assign) NSRect paperRect;
// Paper plus the surrounding margin the canvas leaves around it.
@property (nonatomic, readonly, assign) NSSize canvasSize;
@property (nonatomic, readonly, copy) NSArray<RDLBandFrame *> *bandFrames;

+ (NSSize)canvasSizeForReport:(RDLReport *)report zoom:(CGFloat)zoom;
+ (NSPoint)defaultPaperOrigin;

// `origin` is the band's frame origin or the parent Rectangle's origin.
- (NSRect)rectForItem:(RDLItem *)item origin:(NSPoint)origin;

// Thickness of the strip above and left of a tablix grid that selects the whole region, in model points.
RDLKITUI_EXPORT const CGFloat RDLTablixHandleBand;
RDLKITUI_EXPORT NSRect RDLTablixHandleRect(NSRect itemRect);

// Model space to view points: a pure scale, since panning is the scroll view's.
RDLKITUI_EXPORT NSAffineTransform *RDLCanvasViewTransform(CGFloat zoom);
RDLKITUI_EXPORT NSPoint RDLModelPointFromView(NSPoint point, CGFloat zoom);

// NO when the item is not in this report.
- (BOOL)findRectOfItem:(RDLItem *)item rect:(NSRect *)outRect;

// In drawing order: nested Rectangles first, later siblings before earlier. `outKind` gets the handle hit.
- (RDLItem *)itemAtPoint:(NSPoint)point
                    kind:(NSString **)outKind
                 bandKey:(NSString **)outBandKey
                    rect:(NSRect *)outRect;

// Outermost furthest out; each rect includes the bracket's turned-in ends.
+ (NSArray<NSValue *> *)rowGroupBracketsForCount:(NSUInteger)count
                                          inRect:(NSRect)rect;
+ (NSArray<NSValue *> *)columnGroupBracketsForCount:(NSUInteger)count
                                             inRect:(NSRect)rect;

// nil when no band contains `point`.
- (NSString *)bandKeyAtPoint:(NSPoint)point;

// The band's own items only: a marquee around a Rectangle takes the Rectangle.
- (NSArray<RDLItem *> *)itemsIntersectingRect:(NSRect)rect inBandWithKey:(NSString *)bandKey;

// Includes the band's own frame, which a drag also lines up against.
- (NSArray<NSValue *> *)rectsInBandWithKey:(NSString *)bandKey besides:(NSArray<RDLItem *> *)items;

// Includes tablixes nested in Rectangles.
- (NSArray<RDLItem *> *)tablixItemsWithRects:(NSArray<NSValue *> **)outRects;
@end

// A tablix's design-time grid (heading rows and header columns, then the TablixBody's), in model points.
@interface RDLTablixGeometry : NSObject
+ (NSUInteger)rowCountOf:(RDLTablix *)tablix;
// One per level of column grouping; none for a table.
+ (NSUInteger)headerRowCountOf:(RDLTablix *)tablix;
// -1 for a column-heading row.
+ (NSInteger)bodyRowOf:(RDLTablix *)tablix forGridRow:(NSUInteger)row;
+ (NSUInteger)gridRowOf:(RDLTablix *)tablix forBodyRow:(NSUInteger)row;
+ (NSUInteger)columnCountOf:(RDLTablix *)tablix;
// One per level of row grouping.
+ (NSUInteger)headerColumnCountOf:(RDLTablix *)tablix;
// In model points.
+ (CGFloat)widthOfBodyColumn:(NSUInteger)column of:(RDLTablix *)tablix;
+ (CGFloat)heightOfRow:(NSUInteger)row of:(RDLTablix *)tablix;
+ (NSRect)cellRectOf:(RDLTablix *)tablix
            itemRect:(NSRect)itemRect
                 row:(NSUInteger)row
              column:(NSUInteger)column;
// Spans everything a merged cell covers; use this to draw or frame a cell.
+ (NSRect)mergedCellRectOf:(RDLTablix *)tablix
                  itemRect:(NSRect)itemRect
                       row:(NSUInteger)row
                    column:(NSUInteger)column;
// Inside a merge that starts elsewhere; nothing is drawn there.
+ (BOOL)tablix:(RDLTablix *)tablix isCoveredAtRow:(NSUInteger)row column:(NSUInteger)column;
+ (BOOL)tablix:(RDLTablix *)tablix
     isOneCellAtRow:(NSUInteger)row
             column:(NSUInteger)column
              andRow:(NSUInteger)otherRow
             column:(NSUInteger)otherColumn;
// NO outside the grid.
+ (BOOL)tablix:(RDLTablix *)tablix
      itemRect:(NSRect)itemRect
         point:(NSPoint)point
           row:(NSUInteger *)outRow
        column:(NSUInteger *)outColumn;
// nil for an empty cell; in a header position, the header of the member at that level.
+ (RDLItem *)itemOf:(RDLTablix *)tablix inRow:(NSUInteger)row column:(NSUInteger)column;
// Outermost first; a details group has no bracket.
+ (NSArray<NSString *> *)groupBracketLabelsOf:(RDLTablix *)tablix axis:(RDLTablixAxis)axis;
+ (RDLTablixMember *)groupMemberOf:(RDLTablix *)tablix
                           gridRow:(NSUInteger)row
                        gridColumn:(NSUInteger)column
                              axis:(RDLTablixAxis)axis;
// nil for a row-header column, which belongs to the row hierarchy.
+ (RDLTablixCell *)cellOf:(RDLTablix *)tablix inRow:(NSUInteger)row column:(NSUInteger)column;
// Over the row-header columns in a heading row; also gives which corner row.
+ (BOOL)tablix:(RDLTablix *)tablix isCornerAtRow:(NSUInteger)row column:(NSUInteger)column cornerRow:(NSUInteger *)outRow;
// nil when not the corner's or the file wrote no cell there.
+ (RDLTablixCell *)cornerCellOf:(RDLTablix *)tablix inRow:(NSUInteger)row column:(NSUInteger)column;
// -1 for a row-header column.
+ (NSInteger)bodyColumnOf:(RDLTablix *)tablix forGridColumn:(NSUInteger)column;
+ (NSUInteger)gridColumnOf:(RDLTablix *)tablix forBodyColumn:(NSUInteger)column;
// NO for row-header columns (placed by group nesting) and a one-column table.
+ (BOOL)tablix:(RDLTablix *)tablix columnIsMovable:(NSUInteger)column;
// Only in the band above the grid; the left band and the corner move the whole region.
+ (BOOL)tablix:(RDLTablix *)tablix
      itemRect:(NSRect)itemRect
    handleColumnAtPoint:(NSPoint)point
                 column:(NSUInteger *)outColumn;
// The column whose left half holds the point.
+ (BOOL)tablix:(RDLTablix *)tablix
      itemRect:(NSRect)itemRect
    dropColumnAtPoint:(NSPoint)point
               column:(NSUInteger *)outColumn;
// Internal borders only: the last column's right edge is the item's east resize handle.
+ (BOOL)tablix:(RDLTablix *)tablix
      itemRect:(NSRect)itemRect
    columnBorderAtPoint:(NSPoint)point
                 column:(NSUInteger *)outColumn;
@end
