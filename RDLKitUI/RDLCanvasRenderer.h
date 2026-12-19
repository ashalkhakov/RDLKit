// Draws the design canvas from the model, a geometry snapshot and an overlay; mutates nothing.
#import <AppKit/AppKit.h>
#import "RDLPageGeometry.h"

@class RDLEditingContext;
@class RDLItem;
@class RDLPageGeometry;
@class RDLStyle;

// Transient view state the model doesn't hold.
@interface RDLCanvasOverlay : NSObject
// Row and column are grid indices, -1 when none.
@property (nonatomic, strong) RDLItem *hoverTablix;
@property (nonatomic, assign) NSInteger hoverRow;
@property (nonatomic, assign) NSInteger hoverColumn;
@property (nonatomic, strong) RDLItem *dragTablix;
@property (nonatomic, assign) NSInteger dragColumnTarget;  // -1 when none
// Hidden under an open editor: drawn beneath, it shows through on GNUstep and doubles on Cocoa.
@property (nonatomic, strong) RDLItem *editingItem;
// Model space; empty when none.
@property (nonatomic, assign) NSRect marqueeRect;
// Each a rect one unit thick.
@property (nonatomic, copy) NSArray<NSValue *> *guides;
@end

@interface RDLCanvasRenderer : NSObject
- (instancetype)initWithContext:(RDLEditingContext *)context;
- (void)drawGeometry:(RDLPageGeometry *)geometry
             overlay:(RDLCanvasOverlay *)overlay
              bounds:(NSRect)bounds;

// Model space: the canvas inset plus the style's Padding.
+ (NSRect)textRectForStyle:(RDLStyle *)style inRect:(NSRect)rect;
@end
