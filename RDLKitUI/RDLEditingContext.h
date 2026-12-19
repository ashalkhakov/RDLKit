// The editing session a designer's views share, injected rather than global.
#import <AppKit/AppKit.h>
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLEditor.h"
#import "RDLSelection.h"
#import "RDLItemFactory.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif


// Zoom and grid: not document edits, so not dirtying or undoable.
RDLKITUI_EXPORT NSString * const RDLViewStateDidChangeNotification;

RDLKITUI_EXPORT const CGFloat RDLMinimumZoom;
RDLKITUI_EXPORT const CGFloat RDLMaximumZoom;
// Smallest first; also the steps Zoom In and Zoom Out take.
RDLKITUI_EXPORT NSArray<NSNumber *> *RDLZoomStops(void);

@interface RDLEditingContext : NSObject
@property (nonatomic, readonly, strong) RDLDocument *document;
@property (nonatomic, readonly, strong) RDLSelection *selection;
@property (nonatomic, readonly, strong) RDLEditor *editor;

@property (nonatomic, assign) CGFloat zoom;
@property (nonatomic, assign) BOOL showsGrid;

- (instancetype)initWithReport:(RDLReport *)report;
- (instancetype)initWithDocument:(RDLDocument *)document;

- (RDLReport *)report;
- (RDLItem *)selectedItem;
// nil when the selection isn't inside a tablix; only that one shows handles and cells.
- (RDLTablix *)engagedTablix;

// Here rather than on RDLDocument because RDLSamples is the designer's, not the kit's.
- (void)loadBlankReport;
- (void)loadSampleWithId:(NSString *)sampleId;
- (void)loadReport:(RDLReport *)report;

- (void)zoomIn;
- (void)zoomOut;
- (void)toggleGrid;

// Coordinate RDLItemFactory, RDLEditor and the selection.
- (void)addItemOfKind:(RDLItemKind)kind;
// RDLItemKinds.
- (NSArray<NSNumber *> *)allowedElementKinds;
- (NSString *)insertionDescription;
- (void)deleteSelectedItem;

// MS-RDL styles a cell through its contents; made but not inserted, so it is added only if edited. nil unless an empty cell is selected.
- (RDLTextbox *)blankTextboxForSelectedCell;
// NO, doing nothing, unless an empty cell is selected.
- (BOOL)addItemToSelectedEmptyCell:(RDLItem *)item;

// As RDL XML on the general pasteboard.
- (BOOL)copySelectedItem;
- (void)cutSelectedItem;
- (void)pasteItem;
- (BOOL)canPaste;
- (void)duplicateSelectedItem;
- (BOOL)moveSelectedItemInStacking:(RDLStackingMove)move;
- (BOOL)canMoveSelectedItemInStacking:(RDLStackingMove)move;
@end
