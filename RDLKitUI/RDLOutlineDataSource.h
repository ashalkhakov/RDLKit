// The report outline: mirrors the report tree and the selection in both directions.
#import <AppKit/AppKit.h>

@class RDLEditingContext;

@interface RDLOutlineDataSource : NSObject <NSOutlineViewDataSource, NSOutlineViewDelegate>
- (instancetype)initWithOutlineView:(NSOutlineView *)outlineView
                            context:(RDLEditingContext *)context;
- (void)reload;
// Without rebuilding.
- (void)syncSelection;
// Exposed so a check can drive a drag without a mouse.
- (BOOL)outlineView:(NSOutlineView *)outline
         writeItems:(NSArray *)items
       toPasteboard:(NSPasteboard *)pasteboard;
- (NSDragOperation)outlineView:(NSOutlineView *)outline
                  validateDrop:(id<NSDraggingInfo>)info
                  proposedItem:(id)item
            proposedChildIndex:(NSInteger)index;
- (BOOL)outlineView:(NSOutlineView *)outline
         acceptDrop:(id<NSDraggingInfo>)info
               item:(id)item
         childIndex:(NSInteger)index;
@end
