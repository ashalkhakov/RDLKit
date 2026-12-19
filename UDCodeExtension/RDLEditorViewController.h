/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import <UDCodeKit/UDWorkbench.h>
#import <UDCodeKit/UDEditorPanes.h>

@class UDCodeDocument;
@class RDLReportDesigner;

// An .rdl document's tab in UDCode: the designer over the document's text, each
// change written back as one text edit so the text's undo is the only undo.
@interface RDLEditorViewController : NSViewController <UDEditorPanes>

- (instancetype)initWithDocument:(UDCodeDocument *)document workbench:(id<UDWorkbench>)workbench;

@property (nonatomic, readonly, strong) UDCodeDocument *document;
@property (nonatomic, readonly, strong) RDLReportDesigner *designer;
@property (nonatomic, readonly, copy) NSString *problem;

- (IBAction)undo:(id)sender;
- (IBAction)redo:(id)sender;
- (IBAction)showAsText:(id)sender;

@end
