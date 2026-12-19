/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Imports and helpers shared by the designer suites.
#import <XCTest/XCTest.h>
#import <AppKit/AppKit.h>
#import "RDLKit.h"
#import "RDLChange.h"
#import "RDLDocument.h"
#import "RDLEditor.h"
#import "RDLSelection.h"
#import "RDLItemFactory.h"
#import "RDLSamples.h"

static inline RDLValue *RDLV(NSString *source) {
  return [RDLValue valueWithSource:source];
}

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

// GNUstep cannot cache a windowless view into a bitmap, so there it draws into a bitmap context itself.
NSBitmapImageRep *RDLRenderViewRegion(NSView *view, NSRect rect);

// On GNUstep nothing that touches a font may run before the shared application exists.
@interface RDLDesignerTestCase : XCTestCase
@end
