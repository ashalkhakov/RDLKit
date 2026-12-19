/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Base of every designer UI test.
#import <XCTest/XCTest.h>
#import <AppKit/AppKit.h>
#import "RDLUIDriver.h"
#import <objc/runtime.h>
#import "RDLKit.h"
// The app's classes are found by name (RDLUIClass), never linked against.
#import "RDLDocument.h"
#import "RDLEditingContext.h"
#import "RDLDesignerWindow.h"
#import "RDLCanvasView.h"
#import "RDLPageGeometry.h"
#import "RDLSelection.h"

@interface RDLUITestCase : XCTestCase

// Frontmost first.
- (NSArray<RDLDocument *> *)documents;
- (RDLDesignerWindow *)designerOf:(RDLDocument *)doc;
- (RDLCanvasView *)canvasOf:(RDLDocument *)doc;
- (RDLEditingContext *)contextOf:(RDLDocument *)doc;
- (id)outlet:(NSString *)name of:(RDLDocument *)doc;

// Made through File > New Report…, Blank, Create.
- (RDLDocument *)newBlankReport;
// A sample ("HarborDispatch") and what it reads, copied to a folder of its own.
- (NSURL *)copyOfSample:(NSString *)name;
- (RDLDocument *)openWithFileMenu:(NSURL *)url;

// In the canvas view's coordinates.
- (NSRect)rectOfItem:(RDLItem *)item inDocument:(RDLDocument *)doc;
- (void)clickItem:(RDLItem *)item inDocument:(RDLDocument *)doc flags:(NSEventModifierFlags)flags;
// `kind` is the title the Add Element panel offers ("Textbox").
- (RDLItem *)addElement:(NSString *)kind toDocument:(RDLDocument *)doc;
- (void)typeInto:(NSTextField *)field text:(NSString *)text;
- (BOOL)clickTab:(NSString *)label inBar:(NSString *)bar of:(RDLDocument *)doc;

- (void)closeEverything;

@end
