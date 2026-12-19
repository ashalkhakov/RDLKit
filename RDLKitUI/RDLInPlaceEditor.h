// The canvas's double-click edit session, isolated for its Cocoa workarounds (begin on mouseUp, no -selectText:, etc.).
#import <AppKit/AppKit.h>

@class RDLEditingContext;
@class RDLInPlaceEditor;
@class RDLItem;
@class RDLPageGeometry;

@protocol RDLInPlaceEditorHost <NSObject>
// Asked fresh each time: the report may change between the click and the edit starting.
- (RDLPageGeometry *)editorGeometry;
- (void)editorSessionDidChange;
@end

@interface RDLInPlaceEditor : NSObject
- (instancetype)initWithContext:(RDLEditingContext *)context hostView:(NSView *)hostView;
@property (nonatomic, weak) id<RDLInPlaceEditorHost> host;

@property (nonatomic, readonly) BOOL isEditing;
@property (nonatomic, readonly, strong) RDLItem *editingItem;

// A tablix's cell textbox under `point`; does nothing for kinds with no editable text.
- (void)beginEditingItem:(RDLItem *)item itemRect:(NSRect)itemRect point:(NSPoint)point;
- (void)beginEditingItem:(RDLItem *)item;

- (void)commit;
@end
