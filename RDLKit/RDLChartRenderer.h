#import <Foundation/Foundation.h>
#import "RDLCompatibility.h"
#import "RDLReport.h"

// Chart geometry worked out once for the PDF and HTML backends and the designer canvas; no AppKit.
typedef NS_ENUM(NSInteger, RDLChartShapeKind) {
  RDLChartShapeRect,     // bars, columns, legend swatches, plot background
  RDLChartShapeLine,     // axes, gridlines, tick marks
  RDLChartShapePolyline, // line series
  RDLChartShapePolygon,  // area series
  RDLChartShapeWedge,    // pie and doughnut slices
  RDLChartShapeEllipse,  // scatter and bubble points, line markers
  RDLChartShapeText,
};

typedef NS_ENUM(NSInteger, RDLChartTextAnchor) {
  RDLChartTextAnchorStart = 0, // x is the left edge
  RDLChartTextAnchorMiddle,
  RDLChartTextAnchorEnd,
};

@interface RDLChartShape : NSObject
@property (nonatomic, assign) RDLChartShapeKind kind;
// In the units of the plan's rect, y increasing downwards.
@property (nonatomic, assign) NSRect rect;
// +[NSValue valueWithPoint:] boxes.
@property (nonatomic, copy) NSArray<NSValue *> *points;
@property (nonatomic, copy) NSString *fill;   // "#rrggbb", nil for none
@property (nonatomic, copy) NSString *stroke; // "#rrggbb", nil for none
@property (nonatomic, assign) CGFloat lineWidth;
@property (nonatomic, assign) CGFloat opacity;
// Degrees clockwise from twelve o'clock; innerRadius > 0 is a doughnut, rect the outer circle's bounding square.
@property (nonatomic, assign) CGFloat startAngle, endAngle, innerRadius;
// Drawn at rect.origin, anchored horizontally per `anchor`, with rect.origin.y the baseline.
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) RDLChartTextAnchor anchor;
@property (nonatomic, assign) CGFloat fontSize;
@property (nonatomic, assign) BOOL bold;
@property (nonatomic, assign) BOOL italic;
// nil for the backend's own chart font.
@property (nonatomic, copy) NSString *fontFamily;
// Degrees, anticlockwise, about the anchor point.
@property (nonatomic, assign) CGFloat rotation;
@end

// The bounding rectangle of `rect`'s turned corners.
NSRect RDLTurnedRect(NSAffineTransform *t, NSRect rect);

@interface RDLChartRenderer : NSObject
// Back to front; empty when there is nothing to draw.
+ (NSArray<RDLChartShape *> *)shapesForChart:(RDLLaidOutChart *)chart inRect:(NSRect)rect;
// Independent of any font engine so the geometry is the same everywhere.
+ (CGFloat)approximateWidthOfText:(NSString *)text atSize:(CGFloat)fontSize bold:(BOOL)bold;
// The context must be flipped (origin top left).
+ (void)drawChart:(RDLLaidOutChart *)chart inRect:(NSRect)rect;
// An empty `cut` means no cut. A label wholly outside it is left out, so it is not in a PDF's text either.
+ (void)drawChart:(RDLLaidOutChart *)chart inRect:(NSRect)rect cutTo:(NSRect)cut;
@end
