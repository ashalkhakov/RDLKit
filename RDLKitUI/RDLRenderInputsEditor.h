/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLParameterPrompts;

// Modal panel for a render's parameter values, reader language and data documents; Cancel restores every value.
@interface RDLRenderInputsEditor : NSObject

// YES when accepted.
+ (BOOL)runForContext:(RDLEditingContext *)context;

// Built but not shown, for checks without a modal session.
+ (instancetype)editorForContext:(RDLEditingContext *)context;

@property (nonatomic, readonly, strong) NSWindow *window;
@property (nonatomic, readonly, strong) RDLParameterPrompts *prompts;
// One row per data source.
@property (nonatomic, readonly, copy) NSArray<NSTextField *> *documentFields;
// Whether each source reads the report's embedded data or the file.
@property (nonatomic, readonly, copy) NSArray<NSPopUpButton *> *readsPops;
// Empty means this machine's. Applied on OK.
@property (nonatomic, readonly, strong) NSComboBox *languageBox;

- (void)accept:(id)sender;
- (void)cancel:(id)sender;
// Fields are read on OK; this only fills one in.
- (void)chooseDocument:(id)sender;
- (void)useReportDefaults:(id)sender;
// Prompts write through to the document as used, so Cancel must undo that.
- (void)putValuesBack;
// The language goes to the document (not an edit); changed documents go into the report as one undo step.
- (BOOL)apply;
@end
