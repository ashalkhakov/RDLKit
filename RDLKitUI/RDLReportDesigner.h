/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLReportDataSource.h"

@class RDLReport;
@class RDLReportDesigner;

// All optional.
@protocol RDLReportDesignerDelegate <NSObject>
@optional
// After an edit, undo or redo.
- (void)reportDesignerDidChange:(RDLReportDesigner *)designer;
- (void)reportDesigner:(RDLReportDesigner *)designer didChangeDirty:(BOOL)dirty;
// Return YES if the host opened it; NO (or unimplemented) opens it in a designer window of its own.
- (BOOL)reportDesigner:(RDLReportDesigner *)designer openSubreportAtURL:(NSURL *)url;
// While hosted: the host brings the part forward in its pane.
- (void)reportDesigner:(RDLReportDesigner *)designer showPart:(NSViewController *)part;
@end

// For a host's own menus: send `action` to the first responder (target nil); the designer performs and validates it.
@interface RDLReportDesignerCommand : NSObject
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly) SEL action;
// "" for none.
@property (nonatomic, readonly, copy) NSString *keyEquivalent;
@property (nonatomic, readonly) NSUInteger keyEquivalentModifierMask;
// Edit, Arrange, View or Report.
@property (nonatomic, readonly, copy) NSString *group;
@end

// The report designer as a component; the host owns the file, undo manager and windows.
// The host window's delegate returns -undoManager and -fieldEditorForClient: for clients inside the designer.
@interface RDLReportDesigner : NSViewController
// A blank report.
- (instancetype)init;
- (instancetype)initWithReport:(RDLReport *)report;
- (instancetype)initWithReport:(RDLReport *)report undoManager:(NSUndoManager *)undoManager;

// Edits change it in place.
@property (nonatomic, readonly, strong) RDLReport *report;
// Loads without undo or dirty. `baseURL` is the folder relative names (data, subreports, images) resolve against.
- (BOOL)loadData:(NSData *)data baseURL:(NSURL *)baseURL error:(NSError **)error;
// Relative names resolve beside the file.
- (BOOL)loadURL:(NSURL *)url error:(NSError **)error;
- (void)loadReport:(RDLReport *)report baseURL:(NSURL *)baseURL;
// UTF-8.
- (NSData *)RDLData;
- (NSString *)RDLString;
@property (nonatomic, copy) NSURL *baseURL;

// Since loaded or last marked saved.
@property (nonatomic, readonly, getter=isDirty) BOOL dirty;
- (void)markSaved;
- (NSUndoManager *)undoManager;

@property (nonatomic, weak) id<RDLReportDesignerDelegate> delegate;
@property (nonatomic, weak) id<RDLReportDataSource> dataSource;

// YES by default; set NO before moving the corresponding pane into a host view.
@property (nonatomic, assign) BOOL embedsSidePanes;
@property (nonatomic, assign) BOOL embedsGroupsPane;
@property (nonatomic, readonly, strong) NSView *editorPane;
@property (nonatomic, readonly, strong) NSView *navigatorPane;
@property (nonatomic, readonly, strong) NSView *inspectorPane;
@property (nonatomic, readonly, strong) NSView *groupsPane;

// Spread over an IDE-like host (UDCode): set YES once before the view shows; the side panes become the host's.
@property (nonatomic, assign, getter=isHosted) BOOL hosted;
// While hosted: Report, Attributes and Style, the insert palette, and the groups.
- (NSArray<NSViewController *> *)inspectorControllers;
@property (nonatomic, readonly, strong) NSViewController *insertController;
@property (nonatomic, readonly, strong) NSViewController *groupsController;

// nil for a client outside this designer's view.
- (id)fieldEditorForClient:(id)client;

// nil when reading noted nothing.
+ (NSString *)openingNotesForReport:(RDLReport *)report;

// In the order the app's menus list them.
+ (NSArray<RDLReportDesignerCommand *> *)commands;
// NO when the command is not available now.
- (BOOL)performCommand:(SEL)action;

// NO when the report has no item of that name.
- (BOOL)selectItemNamed:(NSString *)name;
// nil when none is.
- (NSString *)selectedItemName;

// Cut, Copy, Paste, Delete, Duplicate, Select All and Arrange are the canvas's (see +commands).
- (IBAction)addElement:(id)sender;
- (IBAction)removeElement:(id)sender;
- (IBAction)delete:(id)sender;
- (IBAction)showPreview:(id)sender;
- (IBAction)preview:(id)sender;
- (IBAction)exportPDF:(id)sender;
- (IBAction)exportHTML:(id)sender;
- (IBAction)printReport:(id)sender;
- (IBAction)zoomIn:(id)sender;
- (IBAction)zoomOut:(id)sender;
- (IBAction)toggleGrid:(id)sender;
- (IBAction)toggleGroupsPane:(id)sender;
// Report Builder's View > Parameters: the prompt grid over the canvas.
- (IBAction)toggleParametersPane:(id)sender;
- (IBAction)editSubreport:(id)sender;
- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item;
@end
