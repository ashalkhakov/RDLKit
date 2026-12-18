/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
//
// What every designer suite includes: the imports, and the helpers more than
// one of them uses. A helper only one suite calls lives in that suite's file,
// beside what it serves.
#import <XCTest/XCTest.h>
#import <AppKit/AppKit.h>
#import "RDLKit.h"
#import "RDLChange.h"
#import "RDLDocument.h"
#import "RDLEditor.h"
#import "RDLSelection.h"
#import "RDLItemFactory.h"
#import "RDLSamples.h"

// A value as a report file writes it: text, or an expression when it starts
// with "=". nil for empty text.
static inline RDLValue *RDLV(NSString *source) {
  return [RDLValue valueWithSource:source];
}

// A column of a table to build, everything said: what the tests' tables are
// made of.
static inline RDLTablixColumnSpec *RDLTestColumn(CGFloat width, NSString *header, NSString *value,
                                                 NSString *aggregate, RDLTextAlign align,
                                                 RDLTablixColumnKind kind, NSString *report) {
  RDLTablixColumnSpec *spec = [RDLTablixColumnSpec columnWithHeader:header value:value width:width];
  spec.aggregate = aggregate;
  spec.align = align;
  spec.kind = kind;
  spec.report = report;
  return spec;
}
#import "RDLRichTextFormatter.h"
#import "RDLRichTextCodec.h"
#import "RDLRichTextEditor.h"
#import "RDLInsertPalette.h"
#import "RDLCanvasView.h"
#import "RDLInspectorFields.h"
#import "RDLPageGeometry.h"
#import "RDLEditingContext.h"
#import "RDLExpressionHelper.h"
#import "RDLDatasetNavigator.h"
#import "RDLExpressionField.h"
#import "RDLExpressionEditor.h"
#import "RDLInspectorView.h"
#import "RDLDesignerWindow.h"
#import "DMTabBar.h"
#import "RDLDatasetFieldsView.h"
#import "RDLNewReportPanel.h"

NSString *RDLColorMismatch(NSColor *actual, NSColor *expected, NSString *what);
NSButton *RDLFindButtonTitled(NSView *view, NSString *title);
NSString *RDLSourceDirectory(void);
NSString *RDLDesignerFixture(NSString *name);

// A region of a view rendered to a bitmap for a pixel check. On Cocoa this is
// -cacheDisplayInRect:toBitmapImageRep:. GNUstep does not fill a bitmap that
// way for a windowless view -- it raises in -lockFocus, and a hand-made context
// drawn into is left blank until it is flushed -- so there it sets up a bitmap
// context itself, draws the view's rect into it, and flushes before returning.
NSBitmapImageRep *RDLRenderViewRegion(NSView *view, NSRect rect);

// The base every suite here inherits. It exists for one line, and that line is
// load-bearing on GNUstep: nothing that touches a font may run before the
// shared application exists. Inherited rather than copied into each suite --
// there were five copies of it, and splitting the files lost six more.
@interface RDLDesignerTestCase : XCTestCase
@end
