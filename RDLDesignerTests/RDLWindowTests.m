/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// The designer window: its panes, the preview's rulers and zoom, the menu, and palette drops.
#import "RDLCanvasInteraction.h"
#import "RDLInPlaceEditor.h"
#import "RDLGroupPropertiesEditor.h"
#import "RDLItemFactory.h"
#import "RDLEditor.h"
#import "RDLDesignerTestSupport.h"
#import "RDLDataSourceNavigator.h"
#import "RDLAppDelegate.h"
#import "RDLUpgrader.h"
#import "RDLOutlineView.h"
#import "RDLDataView.h"
#import "RDLInsertPalette.h"
#import "RDLFilterEditor.h"
#import "RDLDatasetNavigator.h"
#import "RDLFieldInspectorView.h"
#import "RDLParameterInspectorView.h"
#import "RDLParameterPrompts.h"
#import "RDLRenderInputsEditor.h"
#import "RDLPreviewWindow.h"
#import "RDLProblemsView.h"
#import "RDLGroupsView.h"
#import "RDLParameterLayoutPane.h"
#import "RDLParameterGridView.h"
#import "RDLSourceView.h"
#import "RDLOutlineDataSource.h"
#import "RDLValueListEditor.h"
#import "RDLDatasetOptionsEditor.h"
#import "RDLParameterNavigator.h"
#import "RDLGeneratorWindow.h"
#import "RDLDataSourceView.h"
#import "RDLDatasetFieldsView.h"
#import "RDLFieldInspectorView.h"
#import "RDLDesignerWindow.h"
#import "RDLCanvasRenderer.h"
#import "RDLInspectorView.h"
#import "RDLSubreportParametersEditor.h"
#import <objc/runtime.h>




// Synthesised: these gestures cannot be checked by reading the code.
static NSEvent *RDLMouseEventInView(NSView *view, NSPoint point, NSEventType type,
                                    NSInteger clicks) {
  NSPoint inWindow = [view convertPoint:point toView:nil];
  return [NSEvent mouseEventWithType:type
                            location:inWindow
                       modifierFlags:0
                           timestamp:0
                        windowNumber:[[view window] windowNumber]
                             context:nil
                         eventNumber:0
                          clickCount:clicks
                            pressure:1];
}

@interface RDLCanvasView (RDLTablixMenu)
- (NSMenu *)tablixMenuForGridRow:(NSInteger)gridRow gridColumn:(NSInteger)gridColumn item:(RDLTablix *)tab;
@end

@interface RDLWindowTests : RDLDesignerTestCase
@end
static NSArray<NSString *> *RDLHeadingsOf(RDLTablix *tablix);

static NSEvent *RDLKeyDownEventForWindowTests(unichar c) {
  NSString *text = [NSString stringWithFormat:@"%C", c];
  return [NSEvent keyEventWithType:NSKeyDown
                          location:NSZeroPoint
                     modifierFlags:0
                         timestamp:0
                      windowNumber:0
                           context:nil
                        characters:text
       charactersIgnoringModifiers:text
                         isARepeat:NO
                           keyCode:0];
}


// Parameter prompts are a view of their own, so a pane's controls are not all its direct children.
static NSArray<NSView *> *RDLEveryViewUnder(NSView *view) {
  NSMutableArray<NSView *> *found = [NSMutableArray array];
  for (NSView *v in [view subviews]) {
    [found addObject:v];
    [found addObjectsFromArray:RDLEveryViewUnder(v)];
  }
  return found;
}

@implementation RDLWindowTests

// A wider window's room goes to the page, not to the side panes.
- (void)testTheWindowsPanesFollowTheWindow {
  RDLEditingContext *ctx =
      [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  NSWindow *window = [wc window];
  NSSplitView *split = [wc valueForKey:@"split"];
  NSView *content = [window contentView];

  // GNUstep's NSTabView sizes the selected item's view only once shown in an ordered-in window.
  [window orderFront:nil];
  [window setFrame:NSMakeRect(0, 0, 1200, 800) display:YES];
  NSArray<NSView *> *panes = [split subviews];
  if ([panes count] != 3) {
    XCTFail(@"%@", @"the window is three panes: outline, canvas, inspector");
    return;
  }
  CGFloat leftWas = NSWidth([panes[0] frame]);
  CGFloat centreWas = NSWidth([panes[1] frame]);
  CGFloat rightWas = NSWidth([panes[2] frame]);
  CGFloat splitWas = NSWidth([split frame]);

  [window setFrame:NSMakeRect(0, 0, 1800, 1100) display:YES];
  // A headless CI display may clamp the window, so measure what the split really gained.
  CGFloat splitGrew = NSWidth([split frame]) - splitWas;

  // Windows and GNUstep include the frame's borders, so the content sits inside them.
  NSRect contentRect = [window contentRectForFrameRect:[window frame]];
  NSPoint contentOrigin = NSMakePoint(NSMinX(contentRect) - NSMinX([window frame]),
                                      NSMinY(contentRect) - NSMinY([window frame]));
  if (fabs(NSMinX([content frame]) - contentOrigin.x) > 0.01 ||
      fabs(NSMinY([content frame]) - contentOrigin.y) > 0.01)
    XCTFail(@"%@", [NSString stringWithFormat:@"the content view floats at %@, not at %@",
                                              NSStringFromPoint([content frame].origin),
                                              NSStringFromPoint(contentOrigin)]);
  if (fabs(NSWidth([content frame]) - NSWidth([content bounds])) > 0.01)
    XCTFail(@"%@", @"the content view should be as wide as the window");
  if (fabs(NSWidth([split frame]) - NSWidth([content frame])) > 0.01)
    XCTFail(@"%@", @"the split should span the content view");
  if (NSHeight([split frame]) < NSHeight([content frame]) - 60)
    XCTFail(@"%@", [NSString stringWithFormat:@"the split is %g tall in a %g content view",
                                              NSHeight([split frame]),
                                              NSHeight([content frame])]);

  if (fabs(NSWidth([panes[0] frame]) - leftWas) > 0.01)
    XCTFail(@"%@", @"the outline pane should keep its width");
  if (fabs(NSWidth([panes[2] frame]) - rightWas) > 0.01)
    XCTFail(@"%@", @"the inspector pane should keep its width");
  if (NSWidth([panes[1] frame]) < centreWas + splitGrew - 1)
    XCTFail(@"%@", [NSString stringWithFormat:@"the canvas gained %g of the split's %g",
                                              NSWidth([panes[1] frame]) - centreWas, splitGrew]);

  // The canvas with the Parameters pane over it.
  NSView *canvasScroll = [wc valueForKey:@"canvasArea"];
  NSView *groupsHost = [wc valueForKey:@"groupsHost"];
  if (NSHeight([canvasScroll frame]) + NSHeight([groupsHost frame]) < NSHeight([panes[1] frame]) - 40)
    XCTFail(@"%@", @"the canvas and the groups pane should fill the centre pane between them");
  // A split view lays out in flipped coordinates: "under the canvas" is the last subview.
  NSSplitView *centreSplit = [wc valueForKey:@"centerSplit"];
  if (groupsHost != [[centreSplit subviews] lastObject] || NSHeight([groupsHost frame]) < 60)
    XCTFail(@"%@", @"the groups pane should sit under the canvas in the centre");
  if (fabs(NSWidth([canvasScroll frame]) - NSWidth([panes[1] frame])) > 0.01)
    XCTFail(@"%@", @"and be as wide as it");
  NSOutlineView *outline = [wc valueForKey:@"outline"];
  if (NSHeight([[outline enclosingScrollView] frame]) < NSHeight([panes[0] frame]) - 80)
    XCTFail(@"%@", @"the outline should fill its pane's height");
}

// A zero-width pane has no divider to drag, so the window has a minimum size.
- (void)testTheWindowWillNotShrinkAPaneAway {
  RDLEditingContext *ctx =
      [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  NSWindow *window = [wc window];
  NSSplitView *split = [wc valueForKey:@"split"];
  if ([window minSize].width < 600 || [window minSize].height < 400) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the window's minimum size is %@",
                                              NSStringFromSize([window minSize])]);
    return;
  }
  // A frame set in code may go under the minimum, so every pane gives way, not only the centre.
  for (NSNumber *width in @[ @480, @360, @320 ]) {
    [window setFrame:NSMakeRect(0, 0, [width doubleValue], 400) display:YES];
    for (NSView *pane in [split subviews])
      if (NSWidth([pane frame]) < 1)
        XCTFail(@"%@", [NSString stringWithFormat:@"a pane is squeezed out of existence in a "
                                                  @"%@-point window", width]);
  }
}

// With no room beside the parent, the subreport goes to the middle of the screen, whole.
- (void)testASecondWindowLandsSomewhereItFits {
  RDLEditingContext *ctx =
      [[RDLEditingContext alloc] initWithReport:[RDLSamples harborDispatch]];
  RDLDesignerWindow *parent = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLEditingContext *childCtx =
      [[RDLEditingContext alloc] initWithReport:[RDLSamples harborManifest]];
  RDLDesignerWindow *child = [[RDLDesignerWindow alloc] initWithContext:childCtx];

  NSRect visible = [[[parent window] screen] visibleFrame];
  if (NSIsEmptyRect(visible))
    visible = [[NSScreen mainScreen] visibleFrame];
  [[parent window] setFrame:visible display:YES];
  [parent placeBesideMe:[child window]];

  NSRect placed = [[child window] frame];
  if (!NSContainsRect(visible, placed))
    XCTFail(@"%@", [NSString stringWithFormat:@"the second window landed at %@, "
                                              @"outside the screen's %@",
                                              NSStringFromRect(placed),
                                              NSStringFromRect(visible)]);
  if (NSWidth(placed) < [[child window] minSize].width)
    XCTFail(@"%@", @"and it should not have been squeezed below its minimum width");
  CGFloat left = NSMinX(placed) - NSMinX(visible);
  CGFloat right = NSMaxX(visible) - NSMaxX(placed);
  if (fabs(left - right) > 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"it is not centred: %g points of screen on the "
                                              @"left, %g on the right", left, right]);
}

- (void)testTheSidePanesOpenWideEnoughToReadThem {
  RDLEditingContext *ctx =
      [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  NSSplitView *split = [wc valueForKey:@"split"];
  NSArray<NSView *> *panes = [split subviews];
  if ([panes count] != 3) {
    XCTFail(@"%@", @"the window is three panes");
    return;
  }
  // The sections come out of RDLInspectorSections.xib at a fixed width.
  RDLInspectorView *inspector = [wc valueForKey:@"inspector"];
  CGFloat widest = 0;
  for (NSView *section in [inspector subviews])
    widest = MAX(widest, NSWidth([section frame]));
  if (NSWidth([panes[2] frame]) < widest)
    XCTFail(@"%@", [NSString stringWithFormat:@"the inspector pane opens at %g, "
                                              @"narrower than its %g-point sections",
                                              NSWidth([panes[2] frame]), widest]);
  if (NSWidth([panes[2] frame]) < NSWidth([panes[0] frame]))
    XCTFail(@"%@", @"the inspector pane should be at least as wide as the navigator");
}

// gnustep-make copies resources flat, so the samples keep their directory only by naming it as one.
- (void)testTheSamplesShipAsADirectory {
  NSString *dir = [RDLSourceDirectory() stringByDeletingLastPathComponent];
  NSString *makefile =
      [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:
                                                  @"RDLDesigner/GNUmakefile"]
                                encoding:NSUTF8StringEncoding
                                   error:NULL];
  if (makefile == nil) {
    XCTFail(@"%@", @"could not read the designer's GNUmakefile");
    return;
  }
  if ([makefile rangeOfString:@"\n  Samples\n"].location == NSNotFound)
    XCTFail(@"%@", @"RDLDesigner/GNUmakefile should list the Samples directory as a resource");
  NSString *samples = [dir stringByAppendingPathComponent:@"RDLDesigner/Samples"];
  for (NSString *file in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:samples
                                                                            error:NULL]) {
    if ([file hasPrefix:@"."])
      continue;
    NSString *entry = [@"Samples/" stringByAppendingString:file];
    if ([makefile rangeOfString:entry].location != NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ is named on its own in the GNUmakefile; "
                                                @"it would install flat, outside Samples",
                                                entry]);
  }
  if (![[NSFileManager defaultManager]
          fileExistsAtPath:[samples stringByAppendingPathComponent:@"Samples.plist"]])
    XCTFail(@"%@", @"the samples need a Samples.plist beside them");
}

- (void)testTheReportInspectorCanBeScrolledToItsLastField {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  [[wc window] setFrame:NSMakeRect(0, 0, 1200, 600) display:YES];
  RDLInspectorView *inspector = [wc valueForKey:@"reportInspector"];
  NSScrollView *scroll = [inspector enclosingScrollView];
  if (scroll == nil) {
    XCTFail(@"%@", @"the Report inspector should have somewhere to scroll");
    return;
  }
  if ([scroll documentView] != inspector)
    XCTFail(@"%@", @"and the inspector itself should be what scrolls");

  for (NSString *name in @[ @"leftMarginField", @"rightMarginField", @"topMarginField",
                            @"bottomMarginField", @"pageBGField", @"columnsField" ]) {
    NSView *field = [inspector valueForKey:name];
    if (field == nil || [field isHiddenOrHasHiddenAncestor]) {
      XCTFail(@"%@ is not shown at all", name);
      continue;
    }
    NSRect inDocument = [field convertRect:[field bounds] toView:inspector];
    if (NSMaxY(inDocument) > NSHeight([inspector frame]) + 1)
      XCTFail(@"%@ sits past the bottom of what scrolls (%g of %g)", name, NSMaxY(inDocument),
              NSHeight([inspector frame]));
  }

  NSClipView *clip = [scroll contentView];
  CGFloat furthest = NSHeight([inspector frame]) - NSHeight([clip bounds]);
  if (furthest > 0) {
    [inspector scrollPoint:NSMakePoint(0, furthest)];
    [scroll reflectScrolledClipView:clip];
    if (NSMaxY([clip documentVisibleRect]) < NSHeight([inspector frame]) - 1)
      XCTFail(@"%@", @"scrolling to the end should show the last of the settings");
  }
}

// Counting tabs across the file cannot tell which tab view each sits in.
- (void)testTheRightPanesTabsAreItsOwn {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSTabView *right = [wc valueForKey:@"rightTabView"];
  NSTabView *attributes = [wc valueForKey:@"attributeTabView"];
  DMTabBar *bar = [wc valueForKey:@"rightTabBar"];
  NSArray<NSString *> *wanted = @[ @"report", @"attributes", @"style" ];
  if ([right numberOfTabViewItems] != (NSInteger)[wanted count])
    XCTFail(@"the right pane should hold %lu tabs, it holds %ld", (unsigned long)[wanted count],
            (long)[right numberOfTabViewItems]);
  for (NSUInteger i = 0; i < [wanted count] && i < (NSUInteger)[right numberOfTabViewItems]; i++)
    if (![[[right tabViewItemAtIndex:(NSInteger)i] identifier] isEqualToString:wanted[i]])
      XCTFail(@"tab %lu should be %@, it is %@", (unsigned long)i, wanted[i],
              [[right tabViewItemAtIndex:(NSInteger)i] identifier]);
  if ([attributes numberOfTabViewItems] != 3)
    XCTFail(@"the Attributes tab swaps between three inspectors, not %ld",
            (long)[attributes numberOfTabViewItems]);
  if ([[bar tabBarItems] count] != [wanted count])
    XCTFail(@"the bar should have one item per tab, it has %lu",
            (unsigned long)[[bar tabBarItems] count]);

  for (NSUInteger i = 0; i < [wanted count]; i++) {
    bar.selectedIndex = i;
    [wc rightTabChanged:bar];
    if ([right indexOfTabViewItem:[right selectedTabViewItem]] != (NSInteger)i)
      XCTFail(@"choosing %@ in the bar should show it, the pane shows %@", wanted[i],
              [[right selectedTabViewItem] identifier]);
  }
  bar.selectedIndex = 2;
  [wc rightTabChanged:bar];
  RDLInspectorView *style = [wc valueForKey:@"styleInspector"];
  if (![style isDescendantOf:[[right tabViewItemAtIndex:2] view]])
    XCTFail(@"%@", @"the Style tab should hold the Style inspector");
}

// A designer that can make a diagonal makes one every time a hand slips.
- (void)testDraggingALineNeverSlopesIt {
  RDLReport *report = [RDLReport emptyReportNamed:@"Rules"];
  RDLLine *rule = [[RDLLine alloc] init];
  rule.name = @"HRule";
  rule.left = 0.5;
  rule.top = 1;
  rule.width = 3;
  rule.height = 0;
  [report.body.items addObject:rule];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 1200) context:ctx];
  [ctx.selection selectItem:rule inBandWithKey:@"body"];
  NSRect itemRect = NSZeroRect;
  if (![[canvas geometry] findRectOfItem:rule rect:&itemRect]) {
    XCTFail(@"%@", @"the rule should be on the page");
    return;
  }
  // The corner grip, which on any other item resizes both ways.
  NSPoint grip = NSMakePoint(NSMaxX(itemRect), NSMaxY(itemRect));
  NSPoint to = NSMakePoint(grip.x + 40, grip.y + 40);
  [canvas mouseDown:RDLMouseEventInView(canvas, grip, NSEventTypeLeftMouseDown, 1)];
  [canvas mouseDragged:RDLMouseEventInView(canvas, to, NSEventTypeLeftMouseDragged, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, to, NSEventTypeLeftMouseUp, 1)];
  if (rule.height > 0.0001)
    XCTFail(@"a rule across the page should stay flat, it is %g high", rule.height);
  if (rule.width <= 3.0)
    XCTFail(@"and the drag should have made it longer, it is %g wide", rule.width);

  RDLLine *down = [[RDLLine alloc] init];
  down.name = @"VRule";
  down.left = 5;
  down.top = 1;
  down.width = 0;
  down.height = 2;
  [report.body.items addObject:down];
  [ctx.selection selectItem:down inBandWithKey:@"body"];
  [[canvas geometry] findRectOfItem:down rect:&itemRect];
  grip = NSMakePoint(NSMaxX(itemRect), NSMaxY(itemRect));
  to = NSMakePoint(grip.x + 40, grip.y + 40);
  [canvas mouseDown:RDLMouseEventInView(canvas, grip, NSEventTypeLeftMouseDown, 1)];
  [canvas mouseDragged:RDLMouseEventInView(canvas, to, NSEventTypeLeftMouseDragged, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, to, NSEventTypeLeftMouseUp, 1)];
  if (down.width > 0.0001)
    XCTFail(@"a rule down the page should stay upright, it is %g wide", down.width);
  if (down.height <= 2.0)
    XCTFail(@"and longer than it was, it is %g", down.height);
}

- (void)testTheStyleTabIsNotTheAttributesTab {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  RDLInspectorView *attributes = [wc valueForKey:@"inspector"];
  RDLInspectorView *style = [wc valueForKey:@"styleInspector"];
  NSView *host = [wc valueForKey:@"styleInspectorHost"];
  if (style == nil || host == nil) {
    XCTFail(@"%@", @"the Style tab should have an inspector and a host of its own");
    return;
  }
  if (style == attributes || ![style isDescendantOf:host])
    XCTFail(@"%@", @"the Style tab's inspector should be its own, inside its own host");
  if (style.shows != RDLInspectorShowsStyle)
    XCTFail(@"%@", @"and it should know which tab it is from the start");

  RDLTextbox *box = nil;
  for (RDLItem *item in ctx.report.body.items)
    if (box == nil && [item isKindOfClass:[RDLTextbox class]])
      box = (RDLTextbox *)item;
  [ctx.selection selectItem:box inBandWithKey:@"body"];

  if ([[style valueForKey:@"textStyleBox"] isHidden] || ![[style valueForKey:@"textBox"] isHidden])
    XCTFail(@"%@", @"Style should show how the text looks and not what it says");
  if ([[attributes valueForKey:@"textBox"] isHidden] ||
      ![[attributes valueForKey:@"textStyleBox"] isHidden])
    XCTFail(@"%@", @"Attributes should show what it says and not how it looks");
  NSMutableArray<NSString *> *inStyle = [NSMutableArray array], *inAttributes = [NSMutableArray array];
  for (NSString *name in @[ @"nameBox", @"geoBox", @"textBox", @"textStyleBox", @"moreStyleBox",
                            @"visibilityBox", @"linkBox", @"keepBox" ]) {
    if (![[style valueForKey:name] isHidden])
      [inStyle addObject:name];
    if (![[attributes valueForKey:name] isHidden])
      [inAttributes addObject:name];
  }
  if ([inStyle isEqualToArray:inAttributes])
    XCTFail(@"the two tabs show the same thing: %@", inStyle);
  if ([inStyle count] == 0)
    XCTFail(@"%@", @"the Style tab shows nothing at all");

  if ([[style valueForKey:@"styleRestBox"] isHidden] ||
      ![[attributes valueForKey:@"styleRestBox"] isHidden])
    XCTFail(@"%@", @"the rest of a style belongs to the Style tab");

  [ctx.selection selectReport];
  RDLInspectorView *reportTab = [wc valueForKey:@"reportInspector"];
  if ([[reportTab valueForKey:@"docBox"] isHidden] || [[reportTab valueForKey:@"paperBox"] isHidden])
    XCTFail(@"%@", @"the Report tab should show the report's own settings");
  for (RDLInspectorView *other in @[ attributes, style ])
    for (NSString *section in @[ @"docBox", @"paperBox" ])
      if (![[other valueForKey:section] isHidden])
        XCTFail(@"%@ is shown in a tab that is not the Report tab", section);
  if ([[[attributes valueForKey:@"kindLabel"] stringValue] rangeOfString:@"Report tab"].location ==
      NSNotFound)
    XCTFail(@"Attributes should say where they are, it says %@",
            [[attributes valueForKey:@"kindLabel"] stringValue]);
}

- (void)testTheInspectorsStayAtTheTopOfTheirPanes {
  RDLEditingContext *ctx =
      [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  NSWindow *window = [wc window];
  [window setFrame:NSMakeRect(0, 0, 1200, 700) display:YES];

  // Nothing reloads on a resize: the mask holds its contents at the top.
  [window setFrame:NSMakeRect(0, 0, 1200, 1100) display:YES];
  [self checkInspector:[wc valueForKey:@"reportInspector"] named:@"the Report inspector"];

  [ctx.selection selectItem:[ctx.report.body.items firstObject] inBandWithKey:@"body"];
  [self checkInspector:[wc valueForKey:@"inspector"] named:@"the Attributes inspector"];
}

// Sections are re-placed on every reload, so the label placed once is what shows a drift.
- (void)checkInspector:(RDLInspectorView *)view named:(NSString *)name {
  NSView *label = [view valueForKey:@"kindLabel"];
  if (NSMinY([label frame]) > 12)
    XCTFail(@"%@", [NSString stringWithFormat:@"%@'s title has drifted %g points down its pane",
                                              name, NSMinY([label frame])]);
  CGFloat top = CGFLOAT_MAX;
  NSUInteger shown = 0;
  for (NSView *sub in [view subviews]) {
    if ([sub isHidden] || sub == label)
      continue;
    shown++;
    top = MIN(top, NSMinY([sub frame]));
  }
  if (shown == 0) {
    XCTFail(@"%@", [NSString stringWithFormat:@"%@ shows nothing at all", name]);
    return;
  }
  if (top > 40)
    XCTFail(@"%@", [NSString stringWithFormat:@"%@ starts %g points down its pane", name, top]);
}

- (void)testDesignerWindowShell {
  NSString *dir = [RDLSourceDirectory() stringByDeletingLastPathComponent];
  NSString *xibPath = [dir stringByAppendingPathComponent:@"RDLKitUI/RDLReportDesigner.xib"];
  NSString *xib = [NSString stringWithContentsOfFile:xibPath
                                            encoding:NSUTF8StringEncoding
                                               error:NULL];
  if (xib == nil) {
    XCTFail(@"%@", [NSString stringWithFormat:@"cannot read %@", xibPath]);
    return;
  }

  NSError *err = nil;
  NSRegularExpression *outlets =
      [NSRegularExpression regularExpressionWithPattern:@"outlet property=\"([A-Za-z]+)\""
                                                options:0
                                                  error:&err];
  NSUInteger found = 0;
  for (NSTextCheckingResult *m in
       [outlets matchesInString:xib options:0 range:NSMakeRange(0, [xib length])]) {
    NSString *name = [xib substringWithRange:[m rangeAtIndex:1]];
    found++;
    if ([name isEqualToString:@"delegate"] || [name isEqualToString:@"window"] ||
        [name isEqualToString:@"view"])
      continue;
    NSString *setter = [NSString stringWithFormat:@"set%@%@:", [[name substringToIndex:1] uppercaseString],
                                                  [name substringFromIndex:1]];
    if (![RDLReportDesigner instancesRespondToSelector:NSSelectorFromString(setter)])
      XCTFail(@"%@", [NSString stringWithFormat:
                                   @"the XIB connects %@, which the controller does not declare",
                                   name]);
  }
  if (found < 10)
    XCTFail(@"%@", @"the XIB connects almost nothing; it is not the designer window");

  // The bars take their items in code; the XIB must supply every host, or a pane is unreachable.
  for (NSString *bar in @[ @"leftTabBar", @"rightTabBar" ]) {
    NSString *decl = [NSString stringWithFormat:@"id=\"%@\" customClass=\"DMTabBar\"", bar];
    if ([xib rangeOfString:decl].location == NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ is missing or is not a DMTabBar", bar]);
  }
  NSUInteger bars = [[xib componentsSeparatedByString:@"customClass=\"DMTabBar\""] count] - 1;
  if (bars != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"%lu tab bars; the centre pane and the "
                                              @"attribute swap are not the user's to choose",
                                              (unsigned long)bars]);
  if ([xib rangeOfString:@"id=\"centerMode\""].location == NSNotFound)
    XCTFail(@"%@", @"the centre pane has no Preview/Source control");
  if ([xib rangeOfString:@"id=\"attributeTabView\""].location == NSNotFound)
    XCTFail(@"%@", @"the Attributes tab has nothing to swap between");
  NSUInteger items = [[xib componentsSeparatedByString:@"<tabViewItem "] count] - 1;
  if (items != 14)
    XCTFail(@"%@", [NSString stringWithFormat:@"expected 14 panes across the four tab views, got %lu",
                                              (unsigned long)items]);
  for (NSString *host in @[ @"dataSourceNavigatorHost", @"datasetNavigatorHost",
                            @"parameterNavigatorHost", @"dataSourceHost",
                            @"parameterInspectorHost" ])
    if ([xib rangeOfString:[NSString stringWithFormat:@"id=\"%@\"", host]].location == NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ is missing from the window", host]);
}

static NSTabView *_centerTabViewOf(id wc) {
  return [wc valueForKey:@"centerTabView"];
}

- (void)testDesignerWindowPanesRespond {
  RDLReport *report = [RDLSamples reportWithId:@"letter"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"RDLDesignerWindow.xib did not load");
    return;
  }

  DMTabBar *leftBar = [wc valueForKey:@"leftTabBar"];
  NSTabView *leftTabs = [wc valueForKey:@"leftTabView"];
  DMTabBar *rightBar = [wc valueForKey:@"rightTabBar"];
  NSTabView *rightTabs = [wc valueForKey:@"rightTabView"];
  NSTabView *attributes = [wc valueForKey:@"attributeTabView"];
  if (![leftBar isKindOfClass:[DMTabBar class]] || ![rightBar isKindOfClass:[DMTabBar class]]) {
    XCTFail(@"%@", @"the tab bars did not come out of the XIB as DMTabBars");
    return;
  }
  if ([[leftBar tabBarItems] count] != 4 || [[rightBar tabBarItems] count] != 3)
    XCTFail(@"%@", [NSString stringWithFormat:@"the bars hold %lu and %lu items",
                                              (unsigned long)[[leftBar tabBarItems] count],
                                              (unsigned long)[[rightBar tabBarItems] count]]);

  leftBar.selectedIndex = 1;
  [wc leftTabChanged:leftBar];
  if ([leftTabs indexOfTabViewItem:[leftTabs selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"the Datasets navigator is not reachable from its tab");
  leftBar.selectedIndex = 0;
  [wc leftTabChanged:leftBar];
  if ([leftTabs indexOfTabViewItem:[leftTabs selectedTabViewItem]] != 0)
    XCTFail(@"%@", @"the Outline navigator is not reachable from its tab");

  rightBar.selectedIndex = 1;
  [wc rightTabChanged:rightBar];
  if ([rightTabs indexOfTabViewItem:[rightTabs selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"the Attributes tab is not reachable from its tab");

  // Built on first visit: its sections are the largest XIB in the application.
  if ([[[wc valueForKey:@"reportInspectorHost"] subviews] count] >= 2)
    XCTFail(@"%@", @"the Report tab should not have been built before it was asked for");
  rightBar.selectedIndex = 0;
  [wc rightTabChanged:rightBar];
  rightBar.selectedIndex = 2;
  [wc rightTabChanged:rightBar];
  if ([wc valueForKey:@"styleInspector"] == nil)
    XCTFail(@"%@", @"the Style tab builds its inspector when it is gone to");
  rightBar.selectedIndex = 1;
  [wc rightTabChanged:rightBar];

  for (NSString *host in @[ @"reportInspectorHost", @"datasetNavigatorHost",
                            @"datasetInspectorHost" ]) {
    NSView *view = [wc valueForKey:host];
    if ([[view subviews] count] < 2)  // the XIB's label, plus what belongs here
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ is still empty", host]);
  }

  RDLSourceView *source = [wc valueForKey:@"sourceView"];
  NSView *sourceHost = [wc valueForKey:@"sourceHost"];
  if (source == nil || ![source isDescendantOf:sourceHost])
    XCTFail(@"%@", @"the source pane is not in the window");
  if (![[wc valueForKey:@"problemsView"] isDescendantOf:[wc valueForKey:@"problemsHost"]])
    XCTFail(@"%@", @"the problems pane is not in the window");
  leftBar.selectedIndex = 3;
  [wc leftTabChanged:leftBar];
  if ([leftTabs indexOfTabViewItem:[leftTabs selectedTabViewItem]] != 3)
    XCTFail(@"%@", @"the Problems pane is not reachable from its tab");
  leftBar.selectedIndex = 0;
  [wc leftTabChanged:leftBar];

  // The source is written when looked at, not on every edit.
  NSTabView *centre = [wc valueForKey:@"centerTabView"];
  [[wc valueForKey:@"centerMode"] setSelectedSegment:0];  // the canvas
  [wc centerModeChanged:nil];
  if (source.live)
    XCTFail(@"%@", @"the source pane is writing the report out while nobody is looking at it");
  [[wc valueForKey:@"centerMode"] setSelectedSegment:1];
  [wc centerModeChanged:nil];
  if ([centre indexOfTabViewItem:[centre selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"choosing Source did not show the source");
  if ([source.sourceText rangeOfString:@"<Report"].location == NSNotFound)
    XCTFail(@"%@", @"the source pane is not showing the report as RDL");

  RDLItem *item = [report.body.items firstObject];
  [ctx.selection selectItem:item inBandWithKey:@"body"];
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 0)
    XCTFail(@"%@", @"an element is selected but the element inspector is not showing");

  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Sales";
  [ctx.editor addDataSet:ds];
  RDLDatasetNavigator *nav = [wc valueForKey:@"datasetNavigator"];
  [wc datasetNavigator:nav didSelectDataSet:ds];
  if ([ctx selectedItem] != nil)
    XCTFail(@"%@", @"the canvas selection survived choosing a dataset");
  // A dataset is not an attribute, so the inspector waits for one to be chosen.
  RDLDatasetFieldsView *fields = [wc valueForKey:@"datasetFields"];
  if (fields.dataSet != ds || [fields isHidden])
    XCTFail(@"%@", @"the centre is not showing the chosen dataset's attributes");
  if ([_centerTabViewOf(wc) indexOfTabViewItem:[_centerTabViewOf(wc) selectedTabViewItem]] != 2)
    XCTFail(@"%@", @"the centre did not switch to the dataset");
}

- (void)testDatasetPanes {
  RDLReport *report = [RDLSamples reportWithId:@"letter"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Files";
  source.dataProvider = @"JSON";
  source.connectString = @"jsondata=[]";
  [report.dataSources addObject:source];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  NSUInteger before = [report.dataSets count];

  RDLDatasetNavigator *nav =
      [[RDLDatasetNavigator alloc] initWithFrame:NSMakeRect(0, 0, 220, 400) context:ctx];
  [nav reload];
  [nav addDataSet:nil];
  if ([report.dataSets count] != before + 1) {
    XCTFail(@"%@", @"the navigator did not add a dataset");
    return;
  }
  RDLDataSet *added = [nav selectedDataSet];
  if (added == nil) {
    XCTFail(@"%@", @"the dataset it added is not selected");
    return;
  }

  [ctx.document.undoManager undo];
  if ([report.dataSets count] != before)
    XCTFail(@"%@", @"undo did not remove the dataset");
  [ctx.document.undoManager redo];

  RDLDatasetFieldsView *fields =
      [[RDLDatasetFieldsView alloc] initWithFrame:NSMakeRect(0, 0, 280, 400) context:ctx];
  fields.dataSet = [nav selectedDataSet];
  [fields addField:nil];
  NSArray<RDLField *> *added2 = [[nav selectedDataSet] fields];
  if ([added2 count] != 1) {
    XCTFail(@"%@", [NSString stringWithFormat:@"expected one field, got %lu",
                                              (unsigned long)[added2 count]]);
    return;
  }
  if (![added2[0] isKindOfClass:[RDLField class]])
    XCTFail(@"%@", @"the field list holds something that is not an RDLField");
  if ([added2[0] dataType] != RDLFieldDataTypeString)
    XCTFail(@"%@", @"a new field should start as String");
}

- (void)testPreviewZoomAndRulers {
  RDLReport *report = [RDLSamples reportWithId:@"letter"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"RDLDesignerWindow.xib did not load");
    return;
  }
  NSScrollView *scroll = [wc valueForKey:@"canvasScroll"];
  NSPopUpButton *zoom = [wc valueForKey:@"zoomPop"];
  if (![scroll rulersVisible] || [scroll horizontalRulerView] == nil ||
      [scroll verticalRulerView] == nil)
    XCTFail(@"%@", @"the preview has no rulers");

  [zoom selectItemWithTitle:@"150%"];
  [wc zoomChanged:zoom];
  if (fabs(ctx.zoom - 1.5) > 0.001)
    XCTFail(@"%@", [NSString stringWithFormat:@"the context is at %.2f, not 1.5", ctx.zoom]);

  [ctx setZoom:1.0];
  if (![[zoom titleOfSelectedItem] isEqualToString:@"100%"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the popup shows %@ after the context went to 100%%",
                                              [zoom titleOfSelectedItem]]);

  // The unit is re-registered per zoom because a ruler measures the view's coordinates.
  [ctx setZoom:2.0];
  NSRulerView *ruler = [scroll horizontalRulerView];
  NSString *unit = [ruler measurementUnits];
  if ([unit rangeOfString:@"2.00"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"the ruler is measuring in %@ at 200%% zoom", unit]);
}

// The About panel is the standard one, so the menu is all there is to check.
- (void)testTheAppMenuNamesTheAppAndHasTheStandardItems {
  RDLAppDelegate *owner = [[RDLAppDelegate alloc] init];
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"MainMenu" bundle:[NSBundle bundleForClass:[self class]]];
  if (![nib instantiateWithOwner:owner topLevelObjects:NULL]) {
    XCTFail(@"%@", @"MainMenu.xib did not load");
    return;
  }
  NSMenu *bar = owner.mainMenu;
  NSMenu *app = [[bar itemAtIndex:0] submenu];
  if (app == nil) {
    XCTFail(@"%@", @"the menu bar did not load");
    return;
  }
  NSDictionary<NSString *, NSString *> *wanted = @{
    @"About RDLDesigner" : @"orderFrontStandardAboutPanel:",
    @"Hide RDLDesigner" : @"hide:",
    @"Hide Others" : @"hideOtherApplications:",
    @"Show All" : @"unhideAllApplications:",
    @"Quit RDLDesigner" : @"terminate:",
  };
  for (NSString *title in wanted) {
    NSMenuItem *item = [app itemWithTitle:title];
    if (item == nil || !sel_isEqual([item action], NSSelectorFromString(wanted[title])))
      XCTFail(@"%@", [NSString stringWithFormat:@"the app menu's %@ should send -%@: %@", title, wanted[title],
                                                item ? NSStringFromSelector([item action]) : @"missing"]);
  }
  if ([app itemWithTitle:@"Services"] == nil)
    XCTFail(@"%@", @"the app menu should have Services");
  NSMenu *window = [[bar itemWithTitle:@"Window"] submenu];
  for (NSString *title in @[ @"Minimize", @"Zoom", @"Bring All to Front" ])
    if ([window itemWithTitle:title] == nil || [[window itemWithTitle:title] action] == NULL)
      XCTFail(@"%@", [NSString stringWithFormat:@"the Window menu should have %@", title]);
  // The versions and the copyright are RDLPortabilityTests'.
  NSString *plistPath = [[RDLSourceDirectory() stringByDeletingLastPathComponent]
      stringByAppendingPathComponent:@"RDLDesigner/RDLDesigner-Info.plist"];
  NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:plistPath];
  for (NSString *key in info)
    if ([info[key] isKindOfClass:[NSString class]] && [info[key] length] == 0)
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ is empty", key]);
}

- (void)testMenuWiring {
  NSString *path = [[RDLSourceDirectory() stringByDeletingLastPathComponent]
      stringByAppendingPathComponent:@"RDLDesigner/MainMenu.xib"];
  NSError *err = nil;
  NSString *xib = [NSString stringWithContentsOfFile:path
                                            encoding:NSUTF8StringEncoding
                                               error:&err];
  if (xib == nil) {
    XCTFail(@"%@", [NSString stringWithFormat:@"cannot read %@: %@", path,
                                               [err localizedDescription]]);
    return;
  }
  // Cocoa logs a missing action when the nib loads and then does nothing.
  NSError *scanError = nil;
  NSRegularExpression *actions =
      [NSRegularExpression regularExpressionWithPattern:
                               @"<action selector=\"([^\"]+)\" target=\"-2\""
                                                options:0
                                                  error:&scanError];
  NSUInteger checked = 0;
  for (NSTextCheckingResult *match in
       [actions matchesInString:xib options:0 range:NSMakeRange(0, [xib length])]) {
    NSString *name = [xib substringWithRange:[match rangeAtIndex:1]];
    checked += 1;
    if (![RDLAppDelegate instancesRespondToSelector:NSSelectorFromString(name)])
      XCTFail(@"%@", [NSString stringWithFormat:@"the menu sends -%@ to the app delegate, which "
                                                @"does not implement it", name]);
  }
  if (checked == 0)
    XCTFail(@"%@", @"no menu item targets File's Owner, which cannot be right");

  for (NSString *documentAction in @[ @"saveDocument:", @"saveDocumentAs:", @"openDocument:" ]) {
    NSString *toOwner = [NSString stringWithFormat:@"<action selector=\"%@\" target=\"-2\"",
                                                   documentAction];
    if ([xib rangeOfString:toOwner].location != NSNotFound)
      XCTFail(@"%@", [NSString stringWithFormat:@"-%@ should go to the responder chain, so the "
                                                @"open document answers it", documentAction]);
  }

  if ([xib rangeOfString:@"title=\"New Report…\""].location == NSNotFound)
    XCTFail(@"%@", @"the File menu should offer New Report…, which opens the wizard");
  // Close together, so this does not pass on an unrelated newDocument: elsewhere.
  NSRange item = [xib rangeOfString:@"id=\"newItem\""];
  if (item.location == NSNotFound) {
    XCTFail(@"%@", @"the New Report menu item is gone");
  } else {
    NSString *rest = [xib substringFromIndex:NSMaxRange(item)];
    NSRange action = [rest rangeOfString:@"newDocument:"];
    NSRange nextItem = [rest rangeOfString:@"<menuItem"];
    if (action.location == NSNotFound ||
        (nextItem.location != NSNotFound && action.location > nextItem.location))
      XCTFail(@"%@", @"New Report… no longer sends -newDocument:, so it does nothing");
  }
}

// A XIB that loads is not one that is connected: an unlinked outlet is nil, and messages to nil are quiet.
- (void)testPanesComeFromTheirXIBs {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];

  RDLDatasetNavigator *nav =
      [[RDLDatasetNavigator alloc] initWithFrame:NSMakeRect(0, 0, 260, 300) context:ctx];
  NSTableView *navTable = [nav valueForKey:@"table"];
  if (navTable == nil || [navTable dataSource] != nav)
    XCTFail(@"%@", @"the navigator's table is not connected to it");
  if ([navTable numberOfRows] != (NSInteger)[report.dataSets count])
    XCTFail(@"%@", @"the navigator's table does not show the report's datasets");
  NSUInteger before = [report.dataSets count];
  [nav addDataSet:nil];
  if ([report.dataSets count] != before + 1 || nav.selectedDataSet == nil)
    XCTFail(@"%@", @"adding a dataset did not select it, so the table is not wired");

  RDLInsertPalette *palette =
      [[RDLInsertPalette alloc] initWithFrame:NSMakeRect(0, 0, 240, 400) context:ctx];
  NSTableView *paletteTable = [palette valueForKey:@"table"];
  if (paletteTable == nil || [paletteTable numberOfRows] != (NSInteger)[palette.rows count])
    XCTFail(@"%@", @"the palette's table does not show its rows");

  RDLDataSet *ds = [report.dataSets firstObject];
  RDLDatasetFieldsView *fields =
      [[RDLDatasetFieldsView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) context:ctx];
  fields.dataSet = ds;
  NSTextField *title = [fields valueForKey:@"title"];
  if (![[title stringValue] isEqualToString:ds.name])
    XCTFail(@"%@", @"the fields view is not showing the dataset's name");
  [title setStringValue:@"Renamed"];
  [fields renameDataSet:title];
  if (![ds.name isEqualToString:@"Renamed"])
    XCTFail(@"%@", @"renaming through the title field did not reach the dataset");
  NSTableView *fieldTable = [fields valueForKey:@"table"];
  if ([fieldTable numberOfRows] != (NSInteger)[[ds fields] count])
    XCTFail(@"%@", @"the fields view's table does not show the dataset's fields");
  // A cell-based table asks the column's data cell, so editable on the column alone changes nothing.
  for (NSString *column in @[ @"name", @"type" ]) {
    NSTableColumn *c = [fieldTable tableColumnWithIdentifier:column];
    if (![[c dataCell] isEditable])
      XCTFail(@"%@", [NSString stringWithFormat:@"the %@ column cannot be edited in place",
                                                column]);
  }

  // The popup is filled in code, which only happens if the outlet arrived.
  RDLFieldInspectorView *inspector =
      [[RDLFieldInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 260, 400) context:ctx];
  NSPopUpButton *typePop = [inspector valueForKey:@"typePop"];
  if ([typePop numberOfItems] == 0)
    XCTFail(@"%@", @"the type popup is empty, so the XIB did not hand it over");
  [inspector showField:[[ds fields] firstObject] ofDataSet:ds];
  NSTextField *nameField = [inspector valueForKey:@"nameField"];
  if (![[nameField stringValue] isEqualToString:[[ds fields] firstObject].name])
    XCTFail(@"%@", @"the inspector's name field is not showing the field");
  if ([nameField isHidden])
    XCTFail(@"%@", @"the inspector is still showing its empty state");
}

// These crash only on GNUstep, and only in a real window, which rebuilds its panes on every structural change.
- (void)testStructuralEditsThroughTheWindow {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }

  RDLDatasetNavigator *nav = [wc valueForKey:@"datasetNavigator"];
  NSUInteger datasets = [report.dataSets count];
  [nav addDataSet:nil];
  if ([report.dataSets count] != datasets + 1)
    XCTFail(@"%@", @"the + did not add a dataset");

  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLBandFrame *body = nil;
  for (RDLBandFrame *f in [[canvas geometry] bandFrames])
    if ([f.bandKey isEqualToString:@"body"])
      body = f;
  if (body == nil) {
    XCTFail(@"%@", @"the report has no body band");
    return;
  }
  NSPoint drop = NSMakePoint(NSMinX(body.frame) + 72, NSMinY(body.frame) + 36);
  for (NSDictionary *binding in @[
         @{ @"expression" : @"=Globals!ExecutionTime", @"label" : @"ExecutionTime" },
         @{ @"expression" : @"=Globals!ReportName", @"label" : @"ReportName" }
       ]) {
    NSUInteger before = [body.band.items count];
    if (![canvas dropBinding:binding atPoint:drop] || [body.band.items count] != before + 1)
      XCTFail(@"%@", [NSString stringWithFormat:@"dropping %@ did nothing",
                                                binding[@"expression"]]);
  }

  RDLTextbox *box = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTextbox class]])
      box = (RDLTextbox *)it;
  [ctx.selection selectItem:box inBandWithKey:@"body"];
  [ctx.editor setValue:RDLV(@"=Globals!ExecutionTime") forKeyPath:@"value" ofItem:box];
  if (![box.value.source isEqualToString:@"=Globals!ExecutionTime"])
    XCTFail(@"%@", @"the textbox did not take the expression");

  // Date formatting is platform-dependent and is decided as a date reaches the page.
  NSArray *pages = [RDLGenerator pagesForReport:report parameters:@{}];
  if ([pages count] == 0)
    XCTFail(@"%@", @"the report with a date in it produced no pages");
  NSUInteger drawn = 0;
  for (RDLLaidOutPage *p in pages)
    drawn += [p.items count];
  if (drawn == 0)
    XCTFail(@"%@", @"nothing was drawn at all");
}

// The drag itself is AppKit's; the pasteboard contents and the drop are ours.
- (void)testInsertPaletteBinding {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLInsertPalette *palette =
      [[RDLInsertPalette alloc] initWithFrame:NSMakeRect(0, 0, 220, 400) context:ctx];

  // Headers are not draggable: there is nothing to bind to a name.
  NSMutableSet *expressions = [NSMutableSet set];
  BOOL sawHeader = NO;
  for (NSDictionary *row in palette.rows) {
    if (row[@"expression"] == nil) {
      sawHeader = YES;
      continue;
    }
    [expressions addObject:row[@"expression"]];
  }
  if (!sawHeader)
    XCTFail(@"%@", @"the palette should group what it offers");
  BOOL sawField = NO, sawParameter = NO, sawGlobal = NO;
  for (NSString *e in expressions) {
    sawField |= [e hasPrefix:@"=Fields!"];
    sawParameter |= [e hasPrefix:@"=Parameters!"];
    sawGlobal |= [e hasPrefix:@"=Globals!"];
  }
  if (!sawField || !sawParameter || !sawGlobal)
    XCTFail(@"%@", [NSString stringWithFormat:@"fields %d, parameters %d, globals %d",
                                              sawField, sawParameter, sawGlobal]);

  RDLCanvasView *canvas =
      [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 1200) context:ctx];
  RDLPageGeometry *geometry = [canvas geometry];
  RDLBandFrame *body = nil;
  for (RDLBandFrame *f in geometry.bandFrames)
    if ([f.bandKey isEqualToString:@"body"])
      body = f;
  if (body == nil) {
    XCTFail(@"%@", @"the report has no body band");
    return;
  }
  NSUInteger before = [body.band.items count];
  NSPoint drop = NSMakePoint(NSMinX(body.frame) + 72, NSMinY(body.frame) + 36);
  if (![canvas dropBinding:@{ @"expression" : @"=Fields!Amount.Value", @"label" : @"Amount" }
                   atPoint:drop]) {
    XCTFail(@"%@", @"the canvas refused a drop inside the body");
    return;
  }
  if ([body.band.items count] != before + 1) {
    XCTFail(@"%@", @"nothing was inserted");
    return;
  }
  RDLTextbox *made = (RDLTextbox *)[body.band.items lastObject];
  if (![made.value.source isEqualToString:@"=Fields!Amount.Value"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the textbox reads %@", made.value]);
  if ([made.name rangeOfString:@"Amount"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"it is named %@", made.name]);
  if ([ctx selectedItem] != made)
    XCTFail(@"%@", @"what was just dropped should be selected");
  if (made.left <= 0 || made.top <= 0)
    XCTFail(@"%@", [NSString stringWithFormat:@"it landed at %.2f, %.2f", made.left, made.top]);

  if ([canvas dropBinding:@{ @"expression" : @"=Fields!Amount.Value", @"label" : @"Amount" }
                  atPoint:NSMakePoint(2, 2)])
    XCTFail(@"%@", @"a drop outside the bands should be refused");
}

- (void)testTheGroupsPaneShowsAndEditsTheHierarchy {
  RDLReport *report = [RDLReport emptyReportNamed:@"Grouped"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Inline";
  [report.dataSources addObject:source];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Sales";
  ds.dataSourceName = @"Inline";
  [ds setFieldNames:@[ @"Region", @"City", @"Amount" ]];
  [report.dataSets addObject:ds];
  RDLTablix *tablix = [[RDLTablix alloc] init];
  tablix.name = @"Table1";
  tablix.dataSetName = @"Sales";
  tablix.left = 0.5;
  tablix.top = 0.5;
  tablix.width = 3.2;
  tablix.height = 0.6;
  tablix.headerHeight = 0.3;
  tablix.rowHeight = 0.28;
  tablix.columnSpecs = @[
    RDLTestColumn(1.6, @"Region", @"=Fields!Region.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
    RDLTestColumn(1.6, @"Amount", @"=Fields!Amount.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil)
  ];
  [tablix rebuildTablix];
  [report.body.items addObject:tablix];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLGroupsView *pane = [[RDLGroupsView alloc] initWithFrame:NSMakeRect(0, 0, 700, 140) context:ctx];

  if ([pane.heading rangeOfString:@"Select"].location == NSNotFound)
    XCTFail(@"the pane should ask for a region, says %@", pane.heading);
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  if ([pane.heading rangeOfString:@"Table1"].location == NSNotFound)
    XCTFail(@"the pane should name the region it is showing, says %@", pane.heading);

  // Report Builder shows the details group as (Details).
  if ([[pane groupsOnAxis:RDLTablixAxisRows] count] != 1 ||
      [pane.heading rangeOfString:@"1 row group"].location == NSNotFound)
    XCTFail(@"the details group should be listed, the pane says %@", pane.heading);

  [pane selectAxis:RDLTablixAxisRows];
  RDLTablixMember *region = [pane addGroupWithExpression:@"=Fields!Region.Value"
                                               placement:RDLGroupPlacementChild];
  if (region == nil || [tablix.rowHierarchy.members count] == 0) {
    XCTFail(@"%@", @"the pane should have added a row group");
    return;
  }
  if (pane.selectedGroup != region || pane.selectedAxis != RDLTablixAxisRows)
    XCTFail(@"%@", @"the group just added should be the one picked out");
  if ([pane.heading rangeOfString:@"2 row groups"].location == NSNotFound)
    XCTFail(@"the pane should count the groups, says %@", pane.heading);

  RDLTablixMember *city = [pane addGroupWithExpression:@"=Fields!City.Value"
                                             placement:RDLGroupPlacementChild];
  if (city == nil || [pane.heading rangeOfString:@"3 row groups"].location == NSNotFound)
    XCTFail(@"a group inside the first should make three with the details, says %@", pane.heading);

  [pane selectAxis:RDLTablixAxisColumns];
  RDLTablixMember *year = [pane addGroupWithExpression:@"=Fields!Amount.Value"
                                             placement:RDLGroupPlacementChild];
  if (year == nil || [pane.heading rangeOfString:@"1 column group"].location == NSNotFound)
    XCTFail(@"the pane should have added a column group, says %@", pane.heading);

  if (![pane selectGroup:city axis:RDLTablixAxisRows])
    XCTFail(@"%@", @"the group that was just added should be one the pane can pick out");
  [pane deleteGroup:nil];
  if ([pane.heading rangeOfString:@"2 row groups"].location == NSNotFound)
    XCTFail(@"deleting the inner group should leave two, says %@", pane.heading);
  [[ctx.document undoManager] undo];
  if ([pane.heading rangeOfString:@"3 row groups"].location == NSNotFound)
    XCTFail(@"undo should put the group back, says %@", pane.heading);

  [pane selectGroup:[[pane groupsOnAxis:RDLTablixAxisRows] lastObject] axis:RDLTablixAxisRows];
  NSMenu *menu = [[pane valueForKey:@"outline"] menu];
  [(id<NSMenuDelegate>)pane menuNeedsUpdate:menu];
  NSMutableArray<NSString *> *titles = [NSMutableArray array];
  for (NSMenuItem *mi in [menu itemArray])
    [titles addObject:[mi title]];
  for (NSString *wanted in @[ @"Add Group", @"Add Total", @"Delete Group", @"Group Properties…" ])
    if (![titles containsObject:wanted])
      XCTFail(@"the menu should offer %@; it offers %@", wanted, titles);
  NSMenu *places = [[menu itemWithTitle:@"Add Group"] submenu];
  for (NSString *wanted in @[ @"Parent Group", @"Child Group", @"Adjacent Above", @"Adjacent Below" ])
    if ([places indexOfItemWithTitle:wanted] < 0)
      XCTFail(@"%@ should be one of the ways to add a group", wanted);
  NSInteger fieldsOnce = [[[places itemWithTitle:@"Child Group"] submenu] numberOfItems];
  [(id<NSMenuDelegate>)pane menuNeedsUpdate:menu];
  places = [[menu itemWithTitle:@"Add Group"] submenu];
  if ([[[places itemWithTitle:@"Child Group"] submenu] numberOfItems] != fieldsOnce)
    XCTFail(@"%@", @"asking for the menu again should not offer the fields twice");
  for (NSMenuItem *mi in [[[places itemWithTitle:@"Child Group"] submenu] itemArray])
    if ([mi target] != pane || [mi action] == NULL)
      XCTFail(@"%@ should reach the pane", [mi title]);
  if ([[menu itemWithTitle:@"Group Properties…"] target] != pane)
    XCTFail(@"%@", @"the XIB's commands should be connected to the pane");
  NSMenuItem *onCity = [[[places itemWithTitle:@"Child Group"] submenu] itemWithTitle:@"City"];
  if (onCity == nil) {
    XCTFail(@"%@", @"the dataset's fields should be offered to group on");
    return;
  }
  [pane addGroupFromMenu:onCity];
  if ([pane.heading rangeOfString:@"4 row groups"].location == NSNotFound)
    XCTFail(@"grouping on a field from the menu should add a group, the pane says %@", pane.heading);
  [[ctx.document undoManager] undo];

  NSUInteger rowsBefore = [tablix.tablixBody.rows count];
  [(id<NSMenuDelegate>)pane menuNeedsUpdate:menu];
  NSMenuItem *after = [[[menu itemWithTitle:@"Add Total"] submenu] itemWithTitle:@"After"];
  [pane addTotalFromMenu:after];
  if ([tablix.tablixBody.rows count] <= rowsBefore)
    XCTFail(@"%@", @"a total should add a row");

  // Through the pane's own list: a structural edit builds new members.
  RDLTablixMember *outermost = [[pane groupsOnAxis:RDLTablixAxisRows] lastObject];
  [pane selectGroup:outermost axis:RDLTablixAxisRows];
  RDLGroupPropertiesEditor *editor = [RDLGroupPropertiesEditor editorForGroup:pane.selectedGroup
                                                                         axis:pane.selectedAxis
                                                                     ofTablix:tablix
                                                                      context:ctx];
  if (editor == nil)
    XCTFail(@"%@", @"the group the pane has picked out should open in the properties panel");
}

// The viewer's bar puts each prompt in its cell; a hidden one leaves its cell empty, a row of nothing takes no room.
- (void)testPromptsSitInTheirParameterLayoutCells {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asks"];
  for (NSString *name in @[ @"A", @"B", @"Quiet", @"C" ]) {
    RDLParameter *p = [report newParameter];
    p.name = name;
    p.prompt = name;
    p.hidden = [name isEqualToString:@"Quiet"];
    [report.parameters addObject:p];
  }
  RDLParameterLayout *layout = [RDLParameterLayout defaultLayout];
  layout.numberOfRows = 3;
  layout.cells = @[ [RDLParameterCell cellWithParameterName:@"A" column:2 row:0],
                    [RDLParameterCell cellWithParameterName:@"B" column:0 row:0],
                    [RDLParameterCell cellWithParameterName:@"Quiet" column:0 row:1],
                    [RDLParameterCell cellWithParameterName:@"C" column:1 row:2] ];
  report.parameterLayout = layout;
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterPrompts *prompts = [[RDLParameterPrompts alloc] initWithFrame:NSMakeRect(0, 0, 400, 0) document:ctx.document];
  prompts.followsLayout = YES;
  [prompts reload];
  NSMutableDictionary<NSString *, NSValue *> *fields = [NSMutableDictionary dictionary];
  for (NSView *v in RDLEveryViewUnder(prompts))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable])
      fields[report.parameters[(NSUInteger)[(NSTextField *)v tag]].name] = [NSValue valueWithRect:[v frame]];
  XCTAssertEqual([fields count], 3u, @"the hidden one is not asked: %@", fields);
  NSRect a = [fields[@"A"] rectValue], b = [fields[@"B"] rectValue], c = [fields[@"C"] rectValue];
  XCTAssertEqual(NSMinY(a), NSMinY(b), @"one row");
  XCTAssertGreaterThan(NSMinX(a), NSMinX(b), @"A is two columns along");
  XCTAssertGreaterThan(NSMinX(c), NSMinX(b));
  XCTAssertLessThan(NSMinX(c), NSMinX(a));
  RDLParameterLayout *without = [layout copy];
  [without moveParameterNamed:@"Quiet" toColumn:3 row:0];
  [without moveParameterNamed:@"C" toColumn:1 row:1];
  report.parameterLayout = without;
  [prompts reload];
  for (NSView *v in RDLEveryViewUnder(prompts))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable] && [(NSTextField *)v tag] == 3)
      XCTAssertEqual(NSMinY([v frame]), NSMinY(c), @"the hidden prompt's row takes no room");

  prompts.followsLayout = NO;
  [prompts reload];
  NSMutableArray<NSValue *> *column = [NSMutableArray array];
  for (NSView *v in RDLEveryViewUnder(prompts))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable])
      [column addObject:[NSValue valueWithRect:[v frame]]];
  for (NSValue *frame in column)
    XCTAssertEqual(NSMinX([frame rectValue]), NSMinX([column[0] rectValue]), @"the data pane's prompts are one column");
}

- (void)testADateIsAskedForWithADatePicker {
  RDLReport *report = [RDLReport emptyReportNamed:@"Dated"];
  RDLParameter *from = [[RDLParameter alloc] init];
  from.name = @"From";
  from.prompt = @"From";
  from.dataType = RDLParameterDataTypeDateTime;
  from.nullable = YES;
  [report.parameters addObject:from];
  RDLParameter *due = [[RDLParameter alloc] init];
  due.name = @"Due";
  due.prompt = @"Due";
  due.dataType = RDLParameterDataTypeDateTime;
  due.defaultValue = [RDLValue literal:@"2026-03-01"];
  [report.parameters addObject:due];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterPrompts *prompts = [[RDLParameterPrompts alloc] initWithFrame:NSMakeRect(0, 0, 400, 0) document:ctx.document];
  [prompts reload];
  NSMutableArray<NSDatePicker *> *pickers = [NSMutableArray array];
  NSButton *box = nil;
  BOOL typed = NO;
  for (NSView *v in RDLEveryViewUnder(prompts)) {
    if ([v isKindOfClass:[NSDatePicker class]])
      [pickers addObject:(NSDatePicker *)v];
    else if ([v isKindOfClass:[NSButton class]])
      box = (NSButton *)v;
    else if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable])
      typed = YES;
  }
  if ([pickers count] != 2 || typed)
    XCTFail(@"each date should be a date picker, and nothing typed: %lu pickers, a field %d", (unsigned long)[pickers count], typed);
  if (box == nil || [box state] != NSOffState || [pickers[0] isEnabled])
    XCTFail(@"%@", @"the date that may be null and has none: its box unticked, its picker dimmed");
  if ([pickers count] != 2 || box == nil)
    return;
  NSDateComponents *parts = [[NSCalendar currentCalendar] components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                            fromDate:[pickers[1] dateValue]];
  if (parts.year != 2026 || parts.month != 3 || parts.day != 1)
    XCTFail(@"the due date should show its default, 2026-03-01: %@", [pickers[1] dateValue]);
  [box setState:NSOnState];
  [box sendAction:[box action] to:[box target]];
  NSDateComponents *day = [[NSDateComponents alloc] init];
  day.year = 2026;
  day.month = 1;
  day.day = 15;
  [pickers[0] setDateValue:[[NSCalendar currentCalendar] dateFromComponents:day]];
  [pickers[0] sendAction:[pickers[0] action] to:[pickers[0] target]];
  if (![pickers[0] isEnabled] || ![ctx.document.paramValues[@"From"] hasPrefix:@"2026-01-15"])
    XCTFail(@"ticked and set: the parameter has the date, %@", ctx.document.paramValues[@"From"]);
  [box setState:NSOffState];
  [box sendAction:[box action] to:[box target]];
  if ([ctx.document.paramValues[@"From"] length] != 0)
    XCTFail(@"unticked: none, %@", ctx.document.paramValues[@"From"]);
}

// A real report asks for more parameters than a bar can hold, so the asking is a panel.
- (void)testThePreviewAsksForTheParametersBeforeItRenders {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asked"];
  RDLTextbox *shown = [[RDLTextbox alloc] init];
  shown.name = @"Shown";
  shown.value = RDLV(@"=Parameters!Season.Value");
  shown.left = 0.5;
  shown.top = 0.5;
  shown.width = 3;
  shown.height = 0.3;
  [report.body.items addObject:shown];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLPreviewWindow *bare = [[RDLPreviewWindow alloc] initWithContext:ctx];
  [bare refresh];
  NSButton *bareButton = [bare valueForKey:@"inputsButton"];
  if (bareButton == nil || ![bareButton isHidden])
    XCTFail(@"%@", @"a report that asks for nothing and reads nothing offers no button");

  for (NSUInteger i = 0; i < 7; i++) {
    RDLParameter *p = [[RDLParameter alloc] init];
    p.name = [NSString stringWithFormat:@"P%lu", (unsigned long)i + 1];
    p.prompt = [NSString stringWithFormat:@"Ask %lu", (unsigned long)i + 1];
    p.dataType = RDLParameterDataTypeString;
    p.defaultValue = [RDLValue literal:@"x"];
    [report.parameters addObject:p];
  }
  RDLParameter *season = [[RDLParameter alloc] init];
  season.name = @"Season";
  season.prompt = @"Which season?";
  season.dataType = RDLParameterDataTypeString;
  season.defaultValue = [RDLValue literal:@"Spring"];
  [report.parameters addObject:season];

  RDLPreviewWindow *preview = [[RDLPreviewWindow alloc] initWithContext:ctx];
  [preview refresh];
  NSButton *button = [preview valueForKey:@"inputsButton"];
  if ([button isHidden])
    XCTFail(@"%@", @"the report asks for something, so the button should be there");
  // A hand-laid bar of our own put it where GNUstep did not draw it.
  if (![[button superview] isEqual:[[preview window] contentView]] ||
      NSMinY([button frame]) < NSMaxY([[preview valueForKey:@"scroll"] frame]) - 1)
    XCTFail(@"the button belongs in the bar above the pages: %@",
            NSStringFromRect([button frame]));
  if (![[button title] length] || ![button action])
    XCTFail(@"%@", @"and it says what it is and does something");
  // A tool tip does not have to fit in the window.
  if ([[button toolTip] rangeOfString:@"Which season?: Spring"].location == NSNotFound)
    XCTFail(@"the button should say what is set, it says '%@'", [button toolTip]);

  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Invoices";
  source.dataProvider = @"JSON";
  source.connectString = @"jsondoc=invoices.json";
  [report.dataSources addObject:source];
  RDLRenderInputsEditor *panel = [RDLRenderInputsEditor editorForContext:ctx];
  if (panel == nil) {
    XCTFail(@"%@", @"the panel should load");
    return;
  }
  NSTextField *documentField = [[panel documentFields] lastObject];
  if (![[documentField stringValue] isEqualToString:@"invoices.json"] || [documentField delegate] != (id)panel ||
      [documentField isHidden])
    XCTFail(@"%@", @"the source's document should be shown, in a field the panel hears from");
  BOOL chooses = NO;
  for (NSView *view in [[documentField superview] subviews])
    if ([view isKindOfClass:[NSButton class]] && ![view isHidden] && [(NSButton *)view target] == panel &&
        sel_isEqual([(NSButton *)view action], @selector(chooseDocument:)) && [(NSButton *)view tag] == [documentField tag])
      chooses = YES;
  if (!chooses)
    XCTFail(@"%@", @"the source's row should have a Choose… button for it");
  if ([[panel prompts] askedCount] != 8)
    XCTFail(@"the panel should ask for all eight, asks for %lu",
            (unsigned long)[[panel prompts] askedCount]);
  if ([[panel documentFields] count] != 1 ||
      ![[[panel documentFields] firstObject] stringValue] ||
      ![[[[panel documentFields] firstObject] stringValue] isEqualToString:@"invoices.json"])
    XCTFail(@"%@", @"the panel should show the document each source reads");
  NSScrollView *scroll = [panel valueForKey:@"scroll"];
  if (NSHeight([[scroll documentView] frame]) <= NSHeight([[scroll contentView] bounds]))
    XCTFail(@"%@", @"eight parameters and a data source should be more than one screenful");

  NSTextField *typed = nil;
  for (NSView *v in RDLEveryViewUnder([panel prompts]))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable] &&
        [[(NSTextField *)v stringValue] isEqualToString:@"Spring"])
      typed = (NSTextField *)v;
  if (typed == nil) {
    XCTFail(@"%@", @"the season should be asked for on the value the render is using");
    return;
  }
  [typed setStringValue:@"Autumn"];
  [[panel prompts] paramChanged:typed];
  [[[panel documentFields] firstObject] setStringValue:@"winter.json"];
  [panel apply];
  if (![ctx.document.paramValues[@"Season"] isEqualToString:@"Autumn"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the value should reach the document: %@",
                                              ctx.document.paramValues]);
  if ([source.connectString rangeOfString:@"winter.json"].location == NSNotFound)
    XCTFail(@"the document should reach the data source: %@", source.connectString);
  [preview refresh];
  if (![[preview.view.paramValues objectForKey:@"Season"] isEqualToString:@"Autumn"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the render should use what was given: %@",
                                              preview.view.paramValues]);
  if ([[button toolTip] rangeOfString:@"Which season?: Autumn"].location == NSNotFound)
    XCTFail(@"and the button should say so: '%@'", [button toolTip]);
  if ([[button toolTip] rangeOfString:@"Invoices reads"].location == NSNotFound)
    XCTFail(@"as well as what the data is read from: '%@'", [button toolTip]);
}

- (void)testTheDesignerReadsTheReportsTextForTheReaderChosen {
  NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
  NSDictionary *texts = @{ @"en" : @"\"Title\" = \"Invoice\";\n", @"fr" : @"\"Title\" = \"Facture\";\n" };
  for (NSString *language in texts) {
    NSString *lproj = [folder stringByAppendingPathComponent:[language stringByAppendingPathExtension:@"lproj"]];
    [[NSFileManager defaultManager] createDirectoryAtPath:lproj withIntermediateDirectories:YES attributes:nil error:NULL];
    [texts[language] writeToFile:[lproj stringByAppendingPathComponent:@"Invoice.strings"]
                      atomically:YES
                        encoding:NSUTF8StringEncoding
                           error:NULL];
  }
  RDLReport *report = [RDLReport emptyReportNamed:@"Invoice"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Text";
  source.dataProvider = @"JSON";
  source.connectString = @"jsondata=[]";
  [report.dataSources addObject:source];
  RDLDataSet *strings = [[RDLDataSet alloc] init];
  strings.name = RDLStringTableDataSetName;
  strings.dataSourceName = @"Text";
  strings.commandText = @"$[*]";
  [strings setFieldNames:@[ RDLStringTableKeyField, RDLStringTableValueField ]];
  [report.dataSets addObject:strings];
  RDLTextbox *title = [[RDLTextbox alloc] init];
  title.name = @"Title";
  title.value = RDLV(@"=Lookup(\"Title\", Fields!Key.Value, Fields!Value.Value, \"Strings\")");
  title.width = 3;
  title.height = 0.3;
  [report.body.items addObject:title];
  RDLTextbox *missing = [[RDLTextbox alloc] init];
  missing.name = @"Missing";
  missing.value = RDLV(@"=Lookup(\"Nowhere\", Fields!Key.Value, Fields!Value.Value, \"Strings\")");
  missing.top = 0.5;
  missing.width = 3;
  missing.height = 0.3;
  [report.body.items addObject:missing];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDocument *document = ctx.document;
  document.originURL = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"Invoice.rdl"]];

  if (![[document stringTable].localizations isEqual:(@[ @"en", @"fr" ])]) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the text beside the report should be found: %@",
                                              [document stringTable].localizations]);
    return;
  }
  RDLRenderInputsEditor *panel = [RDLRenderInputsEditor editorForContext:ctx];
  if (![[panel.languageBox objectValues] containsObject:@"fr"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the panel should offer the text's languages: %@",
                                              [panel.languageBox objectValues]]);
  [panel.languageBox setStringValue:@"fr-CA"];
  [panel apply];
  if (![document.previewLanguage isEqualToString:@"fr-CA"])
    XCTFail(@"%@", [NSString stringWithFormat:@"OK should give the document the reader: %@", document.previewLanguage]);

  RDLPreviewWindow *preview = [[RDLPreviewWindow alloc] initWithContext:ctx];
  [preview refresh];
  NSString *shown = nil;
  for (RDLLaidOutPage *page in preview.view.pages)
    for (RDLLaidOutItem *item in page.items)
      if ([item.name isEqualToString:@"Title"] && [item isKindOfClass:[RDLLaidOutTextbox class]])
        shown = [(RDLLaidOutTextbox *)item text];
  if (![shown isEqualToString:@"Facture"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the preview should read fr-CA's text, fr's: '%@'", shown]);

  RDLExpressionEditor *editor = [RDLExpressionEditor editorForSource:@"" context:RDLExpressionContextText report:report];
  if (![[editor categoryNames] containsObject:@"Localized Text"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the editor should list the report's text: %@", [editor categoryNames]]);

  NSMutableArray<NSString *> *missingText = [NSMutableArray array];
  for (RDLDiagnostic *d in [RDLChecker checkReport:report stringTable:[document stringTable]])
    if ([d.rule isEqualToString:@"missing-text"])
      [missingText addObject:d.itemName ?: @""];
  if (![missingText isEqual:@[ @"Missing" ]])
    XCTFail(@"%@", [NSString stringWithFormat:@"only the key the text lacks should be flagged: %@", missingText]);
}

// Choosing one keeps the other: the kept rows have to be there next time.
- (void)testTheInputsPanelChoosesBetweenTheKeptDataAndAFile {
  RDLReport *report = [RDLReport emptyReportNamed:@"Tested"];
  RDLDataSource *both = [[RDLDataSource alloc] init];
  both.name = @"Rows";
  both.dataProvider = @"JSON";
  both.connectString = RDLConnectionString(@{ @"jsondata" : @"[{\"N\":1}]",
                                              @"jsondoc" : @"live.json" });
  [report.dataSources addObject:both];
  RDLDataSource *fileOnly = [[RDLDataSource alloc] init];
  fileOnly.name = @"Ledger";
  fileOnly.dataProvider = @"JSON";
  fileOnly.connectString = @"jsondoc=ledger.json";
  [report.dataSources addObject:fileOnly];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLRenderInputsEditor *panel = [RDLRenderInputsEditor editorForContext:ctx];
  if ([[panel readsPops] count] != 2) {
    XCTFail(@"%@", @"each data source should say which of the two it reads");
    return;
  }
  NSPopUpButton *choice = [panel readsPops][0];
  if ([choice numberOfItems] != 2 || ![choice isEnabled])
    XCTFail(@"%@", @"a source holding both should offer both");
  if ([[choice selectedItem] tag] != RDLDocumentSourceEmbedded)
    XCTFail(@"%@", @"with nothing said it reads the data kept in the report");
  if ([[panel readsPops][1] numberOfItems] != 1 || [[panel readsPops][1] isEnabled])
    XCTFail(@"%@", @"a source with no kept data offers no choice");

  [choice selectItemAtIndex:[choice indexOfItemWithTag:RDLDocumentSourceFile]];
  [panel apply];
  NSDictionary *after = RDLConnectionProperties(both.connectString);
  if (RDLDocumentSourceOfProperties(after, RDLDataProviderKindJSON) != RDLDocumentSourceFile)
    XCTFail(@"it should read the file now: %@", both.connectString);
  if ([after[@"jsondata"] length] == 0)
    XCTFail(@"and the kept rows should still be there: %@", both.connectString);
  if (![fileOnly.connectString isEqualToString:@"jsondoc=ledger.json"])
    XCTFail(@"a source with one document should not be rewritten: %@", fileOnly.connectString);

  RDLRenderInputsEditor *again = [RDLRenderInputsEditor editorForContext:ctx];
  NSPopUpButton *back = [again readsPops][0];
  if ([[back selectedItem] tag] != RDLDocumentSourceFile)
    XCTFail(@"%@", @"the panel should open on what the source reads");
  [back selectItemAtIndex:[back indexOfItemWithTag:RDLDocumentSourceEmbedded]];
  [again apply];
  if (RDLDocumentSourceOfProperties(RDLConnectionProperties(both.connectString),
                                    RDLDataProviderKindJSON) != RDLDocumentSourceEmbedded)
    XCTFail(@"back to the kept rows: %@", both.connectString);
}

- (void)testTheInputsPanelGoesBackToTheReportsDefaults {
  RDLReport *report = [RDLReport emptyReportNamed:@"Defaulted"];
  RDLParameter *season = [[RDLParameter alloc] init];
  season.name = @"Season";
  season.prompt = @"Which season?";
  season.dataType = RDLParameterDataTypeString;
  season.defaultValue = [RDLValue literal:@"Spring"];
  [report.parameters addObject:season];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.document setParamValue:@"Autumn" forName:@"Season"];
  RDLRenderInputsEditor *panel = [RDLRenderInputsEditor editorForContext:ctx];
  NSTextField *typed = nil;
  for (NSView *v in RDLEveryViewUnder([panel prompts]))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable])
      typed = (NSTextField *)v;
  if (![[typed stringValue] isEqualToString:@"Autumn"]) {
    XCTFail(@"the panel should open on the value given: '%@'", [typed stringValue]);
    return;
  }
  [panel useReportDefaults:nil];
  if ([ctx.document.paramValues count] != 0)
    XCTFail(@"nothing should be given any more: %@", ctx.document.paramValues);
  NSTextField *now = nil;
  for (NSView *v in RDLEveryViewUnder([panel prompts]))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable])
      now = (NSTextField *)v;
  if (![[now stringValue] isEqualToString:@"Spring"])
    XCTFail(@"the prompt should show the report's own default: '%@'", [now stringValue]);
}

// The prompts write through as they are used, so Cancel must put every value back.
- (void)testCancellingTheInputsPanelChangesNothing {
  RDLReport *report = [RDLReport emptyReportNamed:@"Kept"];
  RDLParameter *season = [[RDLParameter alloc] init];
  season.name = @"Season";
  season.prompt = @"Which season?";
  season.dataType = RDLParameterDataTypeString;
  season.defaultValue = [RDLValue literal:@"Spring"];
  [report.parameters addObject:season];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Invoices";
  source.dataProvider = @"JSON";
  source.connectString = @"jsondoc=invoices.json";
  [report.dataSources addObject:source];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.document setParamValue:@"Summer" forName:@"Season"];

  RDLRenderInputsEditor *panel = [RDLRenderInputsEditor editorForContext:ctx];
  NSTextField *typed = nil;
  for (NSView *v in RDLEveryViewUnder([panel prompts]))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable])
      typed = (NSTextField *)v;
  [typed setStringValue:@"Autumn"];
  [[panel prompts] paramChanged:typed];
  [[[panel documentFields] firstObject] setStringValue:@"winter.json"];
  [panel putValuesBack];
  if (![ctx.document.paramValues[@"Season"] isEqualToString:@"Summer"])
    XCTFail(@"the value should be as it was found: %@", ctx.document.paramValues);
  if ([source.connectString rangeOfString:@"invoices.json"].location == NSNotFound)
    XCTFail(@"the source should be untouched: %@", source.connectString);
  if ([[ctx.document undoManager] canUndo])
    XCTFail(@"%@", @"a cancelled panel leaves nothing to undo");
}

- (void)testThePreviewWalksThroughThePagesAndPrints {
  RDLReport *report = [RDLReport emptyReportNamed:@"Long"];
  report.page.pageWidth = 8.5;
  report.page.pageHeight = 3;  // short pages, so a few lines make several
  report.page.topMargin = 0.25;
  report.page.bottomMargin = 0.25;
  for (NSUInteger i = 0; i < 60; i++) {
    RDLTextbox *line = [[RDLTextbox alloc] init];
    line.name = [NSString stringWithFormat:@"Line%lu", (unsigned long)i + 1];
    line.value = RDLV([NSString stringWithFormat:@"Line %lu", (unsigned long)i + 1]);
    line.left = 0.5;
    line.top = 0.5 * i;
    line.width = 3;
    line.height = 0.3;
    [report.body.items addObject:line];
  }
  report.body.height = 30;  // enough pages that the window has to scroll through them
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLPreviewWindow *preview = [[RDLPreviewWindow alloc] initWithContext:ctx];
  if (preview == nil || preview.window == nil) {
    XCTFail(@"%@", @"the preview window did not load");
    return;
  }
  [preview refresh];
  if (preview.pageCount < 2) {
    XCTFail(@"a report taller than its page should come out as several, came out as %lu",
            (unsigned long)preview.pageCount);
    return;
  }
  if ([preview.status rangeOfString:@"Page 1 of"].location == NSNotFound)
    XCTFail(@"the bar should say which page is showing, says %@", preview.status);

  [preview goToNextPage:nil];
  if (preview.pageIndex != 1)
    XCTFail(@"next should show page 2, shows %lu", (unsigned long)preview.pageIndex + 1);
  [preview goToLastPage:nil];
  if (preview.pageIndex != preview.pageCount - 1)
    XCTFail(@"%@", @"last should show the last page");
  [preview goToNextPage:nil];
  if (preview.pageIndex != preview.pageCount - 1)
    XCTFail(@"%@", @"there is nothing after the last page");
  if ([preview.status rangeOfString:[NSString stringWithFormat:@"of %lu",
                                                               (unsigned long)preview.pageCount]]
          .location == NSNotFound)
    XCTFail(@"the bar should say how many pages there are, says %@", preview.status);
  [preview goToPreviousPage:nil];
  if (preview.pageIndex != preview.pageCount - 2)
    XCTFail(@"%@", @"previous should step back one");
  [preview goToFirstPage:nil];
  if (preview.pageIndex != 0)
    XCTFail(@"%@", @"first should go back to the beginning");

  NSPrintOperation *op = [ctx.document printOperationWithSettings:@{} error:NULL];
  NSRange pages = NSMakeRange(0, 0);
  if (op == nil || ![[op view] knowsPageRange:&pages]) {
    XCTFail(@"%@", @"the document should print as a paginated document");
    return;
  }
  if (pages.length != preview.pageCount)
    XCTFail(@"printing should be %lu pages, is %lu", (unsigned long)preview.pageCount,
            (unsigned long)pages.length);

  RDLDataSource *missing = [[RDLDataSource alloc] init];
  missing.name = @"Missing";
  missing.dataProvider = @"JSON";
  missing.connectString = @"Document=nowhere-at-all.json";
  [report.dataSources addObject:missing];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Nothing";
  ds.dataSourceName = @"Missing";
  [report.dataSets addObject:ds];
  [preview refresh];
  if ([preview.notes length] == 0)
    XCTFail(@"%@", @"a document that is not there should be reported");
}

// A list is a tablix of one cell holding a rectangle; what it repeats is in that rectangle.
- (void)testAFieldDroppedOnAListGoesInWhatItRepeats {
  RDLReport *report = [RDLReport emptyReportNamed:@"Listing"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Inline";
  [report.dataSources addObject:source];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Crates";
  ds.dataSourceName = @"Inline";
  [ds setFieldNames:@[ @"Crate", @"Weight" ]];
  [report.dataSets addObject:ds];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx addItemOfKind:RDLItemKindList];
  RDLTablix *list = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      list = (RDLTablix *)item;
  RDLRectangle *repeated = list ? (RDLRectangle *)[RDLTablixGeometry itemOf:list inRow:0 column:0] : nil;
  if (![repeated isKindOfClass:[RDLRectangle class]]) {
    XCTFail(@"a list should repeat a rectangle, it holds %@", repeated);
    return;
  }

  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 1200) context:ctx];
  NSRect itemRect = NSZeroRect;
  [[canvas geometry] findRectOfItem:list rect:&itemRect];
  NSRect cell = [RDLTablixGeometry cellRectOf:list itemRect:itemRect row:0 column:0];
  NSUInteger inBand = [report.body.items count], inRectangle = [repeated.items count];

  if (![canvas dropBinding:@{ @"expression" : @"=Fields!Crate.Value", @"label" : @"Crate" }
                   atPoint:NSMakePoint(NSMidX(cell), NSMidY(cell))]) {
    XCTFail(@"%@", @"the canvas refused a field dropped on a list");
    return;
  }
  if ([report.body.items count] != inBand)
    XCTFail(@"%@", @"nothing should have landed in the band on top of the list");
  if ([repeated.items count] != inRectangle + 1) {
    XCTFail(@"the field should be in what the list repeats, it holds %lu",
            (unsigned long)[repeated.items count]);
    return;
  }
  RDLTextbox *made = (RDLTextbox *)[repeated.items lastObject];
  if (![made.value.source isEqualToString:@"=Fields!Crate.Value"])
    XCTFail(@"it should be bound to the field, it reads %@", made.value);
  if (made.left < 0 || made.top < 0 || made.width > repeated.width)
    XCTFail(@"%@", @"and should fit inside the rectangle it was put in");
  if ([ctx selectedItem] != made)
    XCTFail(@"%@", @"what was just dropped should be selected");

  [canvas dropBinding:@{ @"expression" : @"=Fields!Weight.Value", @"label" : @"Weight" }
              atPoint:NSMakePoint(NSMidX(cell), NSMidY(cell))];
  RDLTextbox *second = (RDLTextbox *)[repeated.items lastObject];
  if (second == made || second.top < made.top + made.height - 0.001)
    XCTFail(@"the second should sit under the first, at %.3f against %.3f", second.top, made.top);
}

- (void)testAFieldDroppedOnATableFillsTheCell {
  RDLReport *report = [RDLReport emptyReportNamed:@"Filling"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Inline";
  [report.dataSources addObject:source];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Sales";
  ds.dataSourceName = @"Inline";
  [ds setFieldNames:@[ @"Amount", @"Region" ]];
  [report.dataSets addObject:ds];

  RDLTablix *tablix = [[RDLTablix alloc] init];
  tablix.name = @"Table1";
  tablix.dataSetName = @"Sales";
  tablix.left = 0.5;
  tablix.top = 0.5;
  tablix.width = 3.2;
  tablix.height = 0.6;
  tablix.headerHeight = 0.3;
  tablix.rowHeight = 0.28;
  tablix.columnSpecs = @[
    RDLTestColumn(1.6, @"", @"", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
    RDLTestColumn(1.6, @"", @"", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil)
  ];
  [tablix rebuildTablix];
  [report.body.items addObject:tablix];

  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas =
      [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 1200) context:ctx];
  NSRect itemRect = NSZeroRect;
  if (![[canvas geometry] findRectOfItem:tablix rect:&itemRect]) {
    XCTFail(@"%@", @"the table is not on the page");
    return;
  }
  NSUInteger inBand = [report.body.items count];
  NSRect detail = [RDLTablixGeometry cellRectOf:tablix itemRect:itemRect row:1 column:0];
  if (![canvas dropBinding:@{ @"expression" : @"=Fields!Amount.Value", @"label" : @"Amount" }
                   atPoint:NSMakePoint(NSMidX(detail), NSMidY(detail))]) {
    XCTFail(@"%@", @"the canvas refused a field dropped on a cell");
    return;
  }
  if ([report.body.items count] != inBand)
    XCTFail(@"%@", @"a field dropped on a table should not also land in the band");
  RDLTextbox *filled = (RDLTextbox *)[RDLTablixGeometry itemOf:tablix inRow:1 column:0];
  if (![filled.value.source isEqualToString:@"=Fields!Amount.Value"])
    XCTFail(@"the cell should hold the binding, holds %@", filled.value);
  RDLTextbox *heading = (RDLTextbox *)[RDLTablixGeometry itemOf:tablix inRow:0 column:0];
  if (![heading.value.source isEqualToString:@"Amount"])
    XCTFail(@"the blank heading should be named after the field, reads %@", heading.value);
  if ([ctx selectedItem] != filled)
    XCTFail(@"%@", @"what the field landed in should be selected");

  // Binding the cell and naming its column are one step to undo.
  [[ctx.document undoManager] undo];
  if ([filled.value.source length] || [heading.value.source length])
    XCTFail(@"undo should empty both the cell and its heading, reads %@ / %@", filled.value,
            heading.value);
  [[ctx.document undoManager] redo];

  RDLTablixCell *empty = [RDLTablixGeometry cellOf:tablix inRow:1 column:1];
  [ctx.editor setItem:nil inCell:empty ofTablix:tablix];
  NSRect second = [RDLTablixGeometry cellRectOf:tablix itemRect:itemRect row:1 column:1];
  if (![canvas dropBinding:@{ @"expression" : @"=Fields!Region.Value", @"label" : @"Region" }
                   atPoint:NSMakePoint(NSMidX(second), NSMidY(second))]) {
    XCTFail(@"%@", @"the canvas refused a field dropped on an empty cell");
    return;
  }
  RDLTextbox *made = (RDLTextbox *)[RDLTablixGeometry itemOf:tablix inRow:1 column:1];
  if (![made isKindOfClass:[RDLTextbox class]] ||
      ![made.value.source isEqualToString:@"=Fields!Region.Value"])
    XCTFail(@"an empty cell should be given a bound text box, holds %@", made);
  if ([made.name rangeOfString:@"Region"].location == NSNotFound)
    XCTFail(@"it should be named after the field, is named %@", made.name);

  if (![canvas dropBinding:@{ @"expression" : @"=Fields!Region.Value", @"label" : @"Region" }
                   atPoint:NSMakePoint(NSMidX(detail), NSMidY(detail))])
    XCTFail(@"%@", @"the canvas refused a field dropped on a cell that holds one");
  if (![heading.value.source isEqualToString:@"Amount"])
    XCTFail(@"the heading should have been left alone, reads %@", heading.value);
}

- (void)testDatasetAttributesAndInspector {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDataSet *ds = [report.dataSets firstObject];
  if ([[ds fields] count] == 0) {
    XCTFail(@"%@", @"the invoice sample should declare fields");
    return;
  }
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }

  RDLDatasetFieldsView *table = [wc valueForKey:@"datasetFields"];
  RDLFieldInspectorView *inspector = [wc valueForKey:@"fieldInspector"];
  RDLDatasetNavigator *nav = [wc valueForKey:@"datasetNavigator"];
  NSTabView *attributes = [wc valueForKey:@"attributeTabView"];

  [wc datasetNavigator:nav didSelectDataSet:ds];
  if (table.dataSet != ds || [table isHidden])
    XCTFail(@"%@", @"the attributes table is not showing the chosen dataset");
  if (inspector.field != nil)
    XCTFail(@"%@", @"nothing is selected in the table, so nothing should be inspected");

  RDLField *field = [[ds fields] firstObject];
  [wc datasetFieldsView:table didSelectField:field];
  if (inspector.field != field)
    XCTFail(@"%@", @"the inspector is not showing the selected attribute");
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"the Attributes tab should have swapped to the attribute");

  NSTextField *nameField = [inspector valueForKey:@"_nameField"];
  [nameField setStringValue:@"Renamed"];
  [inspector changed:nameField];
  if (![[[ds fields] firstObject].name isEqualToString:@"Renamed"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the field is called %@",
                                              [[ds fields] firstObject].name]);

  NSString *was = ds.name;
  RDLTablix *bound = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTablix class]] &&
        [[(RDLTablix *)it dataSetName] isEqualToString:was])
      bound = (RDLTablix *)it;
  [ctx.editor renameDataSet:ds to:@"Ledger"];
  if (![ds.name isEqualToString:@"Ledger"])
    XCTFail(@"%@", @"the dataset was not renamed");
  if (bound && ![bound.dataSetName isEqualToString:@"Ledger"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the tablix still names %@", bound.dataSetName]);
  [ctx.document.undoManager undo];
  if (![ds.name isEqualToString:was])
    XCTFail(@"%@", @"undo did not put the name back");
  if (bound && ![bound.dataSetName isEqualToString:was])
    XCTFail(@"%@", @"undo left the tablix pointing at the new name");
}

// The canvas hit tests through the geometry; if placement and geometry disagree the item cannot be clicked.
- (void)testDroppedItemIsWhereItWasDropped {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas =
      [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 1200) context:ctx];
  RDLBandFrame *body = nil;
  for (RDLBandFrame *f in [canvas geometry].bandFrames)
    if ([f.bandKey isEqualToString:@"body"])
      body = f;

  NSPoint drop = NSMakePoint(NSMinX(body.frame) + 108, NSMinY(body.frame) + 54);
  [canvas dropBinding:@{ @"expression" : @"=Fields!Amount.Value", @"label" : @"Amount" }
              atPoint:drop];
  RDLItem *made = [ctx selectedItem];
  if (made == nil) {
    XCTFail(@"%@", @"nothing was dropped");
    return;
  }

  NSRect rect = NSZeroRect;
  if (![[canvas geometry] findRectOfItem:made rect:&rect]) {
    XCTFail(@"%@", @"the geometry cannot place the item that was just added");
    return;
  }
  if (!NSPointInRect(drop, rect))
    XCTFail(@"%@", [NSString stringWithFormat:@"dropped at %@ but the item is at %@",
                                              NSStringFromPoint(drop), NSStringFromRect(rect)]);

  NSString *bandKey = nil;
  RDLItem *hit = [[canvas geometry] itemAtPoint:drop kind:NULL bandKey:&bandKey rect:NULL];
  if (hit != made)
    XCTFail(@"%@", [NSString stringWithFormat:@"clicking where it was dropped finds %@",
                                              hit ? hit.name : @"nothing"]);
}


// The attributes pane once sat in the data view's clip view, and the data view's labels drew through it.
- (void)testTheDatasetPaneReplacesTheDataViewRatherThanCoveringIt {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDataSet *ds = [report.dataSets firstObject];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSView *fields = [wc valueForKey:@"datasetFields"];
  NSView *dataView = [wc valueForKey:@"dataView"];
  NSScrollView *dataScroll = [dataView enclosingScrollView];

  if ([fields superview] != [dataScroll superview])
    XCTFail(@"%@", [NSString stringWithFormat:@"the attributes pane hangs off a %@, not the "
                                              @"data view's own host",
                                              [[fields superview] class]]);
  if ([fields isDescendantOf:dataScroll])
    XCTFail(@"%@", @"the attributes pane is inside the data view's scroll view");

  [wc datasetNavigator:[wc valueForKey:@"datasetNavigator"] didSelectDataSet:nil];
  if (![fields isHidden] || [dataScroll isHidden])
    XCTFail(@"%@", @"with no dataset chosen the centre should be the data view");

  [wc datasetNavigator:[wc valueForKey:@"datasetNavigator"] didSelectDataSet:ds];
  if ([fields isHidden] || ![dataScroll isHidden])
    XCTFail(@"%@", @"choosing a dataset should show its attributes and only those");

  [ctx.selection selectItem:[report.body.items firstObject] inBandWithKey:@"body"];
  if (![fields isHidden] || [dataScroll isHidden])
    XCTFail(@"%@", @"selecting an element should hand the centre back to the data view");
}

- (void)testTheTwoKindsOfFieldAreSpeltOut {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDataSet *ds = [report.dataSets firstObject];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  RDLDatasetFieldsView *table = [wc valueForKey:@"datasetFields"];
  RDLFieldInspectorView *inspector = [wc valueForKey:@"fieldInspector"];
  [wc datasetNavigator:[wc valueForKey:@"datasetNavigator"] didSelectDataSet:ds];

  [table addField:nil];
  RDLField *query = [[ds fields] lastObject];
  if ([query isCalculated] || [query.dataField length] == 0)
    XCTFail(@"%@", @"the plus button should add a field read from a column");
  [table addCalculatedField:nil];
  RDLField *calculated = [[ds fields] lastObject];
  if (![calculated isCalculated])
    XCTFail(@"%@", @"the fx plus button should add a calculated field");
  if (calculated.dataField != nil)
    XCTFail(@"%@", @"a calculated field reads no column");
  if (table.selectedField != calculated)
    XCTFail(@"%@", @"the field just added should be the one selected");

  if (![[RDLDatasetFieldsView nameOfKindCalculated:YES] isEqualToString:@"Calculated"] ||
      ![[RDLDatasetFieldsView nameOfKindCalculated:NO] isEqualToString:@"Query"])
    XCTFail(@"%@", @"the two kinds should be named as Report Builder names them");
  if (![[RDLDatasetFieldsView sourceOfField:calculated]
          isEqualToString:[calculated.value source]])
    XCTFail(@"%@", @"a calculated field's source is its expression");
  if (![[RDLDatasetFieldsView sourceOfField:query] isEqualToString:query.dataField])
    XCTFail(@"%@", @"a query field's source is its column");

  [wc datasetFieldsView:table didSelectField:calculated];
  NSPopUpButton *kind = [inspector valueForKey:@"kindPop"];
  NSView *dataFieldField = [inspector valueForKey:@"dataFieldField"];
  NSView *valueField = [inspector valueForKey:@"valueField"];
  if ([kind indexOfSelectedItem] != 1)
    XCTFail(@"%@", @"the Kind popup should say a calculated field is calculated");
  if ([valueField isHidden] || ![dataFieldField isHidden])
    XCTFail(@"%@", @"a calculated field is edited as an expression, not as a column");

  [kind selectItemAtIndex:0];
  [inspector kindChanged:kind];
  if ([calculated isCalculated] || ![calculated.dataField isEqualToString:calculated.name])
    XCTFail(@"%@", @"made a query field, it should read a column and hold no expression");
  if ([dataFieldField isHidden] || ![valueField isHidden])
    XCTFail(@"%@", @"the pane should have swapped to the column box");

  // An empty expression would be written out as a query field again.
  [kind selectItemAtIndex:1];
  [inspector kindChanged:kind];
  if (![calculated isCalculated] || [[calculated.value source] length] == 0)
    XCTFail(@"%@", @"a field made calculated should hold an expression");
  if (calculated.dataField != nil)
    XCTFail(@"%@", @"it should have given up the column it used to read");
}

- (void)testDataSourcesAndDatasetsAreEditedApart {
  NSString *dir = NSTemporaryDirectory();
  NSString *file = [dir stringByAppendingPathComponent:@"rdlkit-pane-rows.json"];
  [@"{\"Row\":[{\"Item\":\"Bowl\",\"Qty\":2},{\"Item\":\"Cup\",\"Qty\":1}]}"
      writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:NULL];

  RDLReport *report = [RDLReport emptyReportNamed:@"Bound"];
  [report.dataSources removeAllObjects];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  ctx.document.fileURL = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"r.rdl"]];

  RDLDataSourceNavigator *sources =
      [[RDLDataSourceNavigator alloc] initWithFrame:NSMakeRect(0, 0, 220, 240) context:ctx];
  [sources addDataSource:nil];
  RDLDataSource *source = sources.selectedDataSource;
  if (source == nil || [report.dataSources count] != 1) {
    XCTFail(@"%@", @"the navigator should have added a source and selected it");
    return;
  }

  RDLDataSourceView *sourcePane =
      [[RDLDataSourceView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) context:ctx];
  sourcePane.dataSource = source;
  NSTextField *nameField = [sourcePane valueForKey:@"nameField"];
  NSPopUpButton *typePop = [sourcePane valueForKey:@"typePop"];
  NSPopUpButton *wherePop = [sourcePane valueForKey:@"wherePop"];
  NSTextField *documentField = [sourcePane valueForKey:@"documentField"];
  NSButton *headerCheck = [sourcePane valueForKey:@"headerCheck"];
  NSTextView *contentView = [sourcePane valueForKey:@"contentView"];

  [nameField setStringValue:@"Docs"];
  [sourcePane rename:nameField];
  [typePop selectItemWithTitle:@"JSON"];
  [wherePop selectItemAtIndex:0];  // a file beside the report
  [documentField setStringValue:@"rdlkit-pane-rows.json"];
  [sourcePane changed:documentField];
  if (![source.name isEqualToString:@"Docs"])
    XCTFail(@"%@", @"the source should have been renamed");
  if (![source.connectString isEqualToString:@"jsondoc=rdlkit-pane-rows.json"])
    XCTFail(@"%@", [NSString stringWithFormat:@"connect string: '%@'", source.connectString]);
  if (![headerCheck isHidden])
    XCTFail(@"%@", @"the CSV questions belong to CSV");

  [typePop selectItemWithTitle:@"CSV"];
  [sourcePane changed:typePop];
  if ([headerCheck isHidden])
    XCTFail(@"%@", @"a CSV source is asked about its header row");
  [headerCheck setState:NSOffState];
  [[sourcePane valueForKey:@"delimiterPop"] selectItemWithTitle:@"Tab"];
  [sourcePane changed:headerCheck];
  NSDictionary *properties = RDLConnectionProperties(source.connectString);
  if (![properties[@"hasheaders"] isEqualToString:@"false"] ||
      ![properties[@"delimiter"] isEqualToString:@"Tab"])
    XCTFail(@"%@", [NSString stringWithFormat:@"csv options: %@", source.connectString]);
  if (![properties[@""] isEqualToString:@"rdlkit-pane-rows.json"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the document was lost: %@", source.connectString]);

  [typePop selectItemWithTitle:@"JSON"];
  [wherePop selectItemAtIndex:1];
  [sourcePane changed:wherePop];
  [contentView setString:@"{\"Row\":[{\"Item\":\"Jug\"}]}"];
  [sourcePane changed:contentView];
  if ([RDLConnectionProperties(source.connectString)[@"jsondata"] length] == 0)
    XCTFail(@"%@", [NSString stringWithFormat:@"embedded content: %@", source.connectString]);
  [wherePop selectItemAtIndex:0];
  [documentField setStringValue:@"rdlkit-pane-rows.json"];
  [sourcePane changed:documentField];

  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Rows";
  [ctx.editor addDataSet:ds];
  RDLDatasetFieldsView *pane =
      [[RDLDatasetFieldsView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) context:ctx];
  pane.dataSet = ds;
  NSPopUpButton *sourcePop = [pane valueForKey:@"sourcePop"];
  NSTextField *query = [pane valueForKey:@"queryField"];
  if ([sourcePop itemWithTitle:@"Docs"] == nil) {
    XCTFail(@"%@", @"the dataset pane should offer the report's sources");
    return;
  }
  [sourcePop selectItemWithTitle:@"Docs"];
  [query setStringValue:@"$.Row[*]"];
  [pane sourceChanged:sourcePop];
  if (![ds.dataSourceName isEqualToString:@"Docs"] ||
      ![ds.commandText isEqualToString:@"$.Row[*]"])
    XCTFail(@"%@", @"choosing a source and a query should write through to the dataset");

  [pane loadData:nil];
  if ([ds.rows count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"loaded %lu rows; %@",
                                              (unsigned long)[ds.rows count],
                                              [[pane valueForKey:@"statusLabel"] stringValue]]);
  if ([[ds fieldNames] count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"fields: %@", [ds fieldNames]]);
  if (!ctx.document.isDirty)
    XCTFail(@"%@", @"discovering fields changes the document");

  [nameField setStringValue:@"Papers"];
  [sourcePane rename:nameField];
  if (![ds.dataSourceName isEqualToString:@"Papers"] || ds.dataSource != source)
    XCTFail(@"%@", @"a renamed source should still be the one the dataset reads");

  // Which is why the file's link is a name.
  [sources removeDataSource:nil];
  if (ds.dataSource != nil || ![ds.dataSourceName isEqualToString:@"Papers"])
    XCTFail(@"%@", @"a removed source should leave the name and drop the pointer");
  [ctx.document.undoManager undo];
  if (ds.dataSource == nil || ![ds.dataSource.name isEqualToString:@"Papers"])
    XCTFail(@"%@", @"undoing the removal should reconnect the dataset");

  [documentField setStringValue:@"not-here.json"];
  [sourcePane changed:documentField];
  [pane loadData:nil];
  NSString *status = [[pane valueForKey:@"statusLabel"] stringValue];
  if ([status length] == 0 || [status rangeOfString:@"row"].location != NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"a missing document should be reported: '%@'",
                                              status]);
  if ([ds.rows count] != 2)
    XCTFail(@"%@", @"a failed load should leave the rows that were there");

  [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];
}

- (void)testChoosingADataSourceShowsItInTheCentre {
  RDLReport *report = [RDLSamples harborManifest];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSTabView *centre = [wc valueForKey:@"centerTabView"];
  RDLDataSourceView *pane = [wc valueForKey:@"dataSourceView"];
  RDLDataSourceNavigator *navigator = [wc valueForKey:@"dataSourceNavigator"];
  RDLDatasetFieldsView *datasetPane = [wc valueForKey:@"datasetFields"];
  RDLDataSource *manifest = [report dataSourceNamed:@"Manifest"];

  [wc dataSourceNavigator:navigator didSelectDataSource:manifest];
  if (pane.dataSource != manifest)
    XCTFail(@"%@", @"the centre should be showing the chosen source");
  if (![[[centre selectedTabViewItem] identifier] isEqualToString:@"dataSource"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the centre is showing %@",
                                              [[centre selectedTabViewItem] identifier]]);
  if (![datasetPane isHidden])
    XCTFail(@"%@", @"choosing a source should put the dataset pane away");

  [wc datasetNavigator:[wc valueForKey:@"datasetNavigator"]
      didSelectDataSet:[report dataSetNamed:@"Crates"]];
  if (![[[centre selectedTabViewItem] identifier] isEqualToString:@"dataset"])
    XCTFail(@"%@", @"choosing a dataset should show the dataset pane");

  [wc dataSourceNavigator:navigator didSelectDataSource:manifest];
  [wc dataSourceNavigator:navigator didSelectDataSource:nil];
  if ([[[centre selectedTabViewItem] identifier] isEqualToString:@"dataSource"])
    XCTFail(@"%@", @"with nothing chosen the centre should not be the data source pane");
}

// A report authored elsewhere carries paths that mean nothing here.
- (void)testTheGeneratorReadsEveryDataSource {
  NSString *dir = NSTemporaryDirectory();
  NSString *csv = [dir stringByAppendingPathComponent:@"rdlkit-gen-stock.csv"];
  [@"Item,Qty\nBowl,2\nCup,1\n" writeToFile:csv atomically:YES encoding:NSUTF8StringEncoding
                                        error:NULL];

  RDLReport *report = [RDLReport emptyReportNamed:@"Two sources"];
  [report.dataSources removeAllObjects];
  RDLDataSource *inlineSource = [[RDLDataSource alloc] init];
  inlineSource.name = @"Inline";
  inlineSource.dataProvider = @"JSON";
  inlineSource.connectString = @"jsondata=[{\"A\":1},{\"A\":2},{\"A\":3}]";
  RDLDataSource *fileSource = [[RDLDataSource alloc] init];
  fileSource.name = @"Stock";
  fileSource.dataProvider = @"CSV";
  fileSource.connectString = @"rdlkit-gen-stock.csv;HasHeaders=true";
  [report.dataSources addObjectsFromArray:@[ inlineSource, fileSource ]];
  for (NSString *name in @[ @"Inline", @"Stock" ]) {
    RDLDataSet *ds = [[RDLDataSet alloc] init];
    ds.name = name;
    ds.dataSourceName = name;
    ds.commandText = [name isEqualToString:@"Inline"] ? @"$[*]" : @"";
    [report.dataSets addObject:ds];
  }

  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  doc.fileURL = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"r.rdl"]];
  RDLGeneratorWindow *gen = [[RDLGeneratorWindow alloc] initWithDocument:doc];
  if ([gen window] == nil) {
    XCTFail(@"%@", @"the generator window did not load");
    return;
  }

  NSString *status = [gen readDataFetchingRemote:NO];
  if ([[report dataSetNamed:@"Inline"].rows count] != 3 ||
      [[report dataSetNamed:@"Stock"].rows count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"read %lu and %lu rows (%@)",
                                              (unsigned long)[[report dataSetNamed:@"Inline"].rows count],
                                              (unsigned long)[[report dataSetNamed:@"Stock"].rows count],
                                              status]);
  if ([status rangeOfString:@"2 datasets"].location == NSNotFound ||
      [status rangeOfString:@"5 rows"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"status said '%@'", status]);
  if ([doc.unreadableDataSources count] != 0)
    XCTFail(@"%@", @"both documents were read, so neither needs finding");

  fileSource.connectString = @"somewhere-else.csv;HasHeaders=true";
  status = [gen readDataFetchingRemote:NO];
  if ([status rangeOfString:@"Stock"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"the missing document should be named: %@",
                                              status]);
  if ([[report dataSetNamed:@"Inline"].rows count] != 3)
    XCTFail(@"%@", @"one source failing should not stop the others");
  NSArray *missing = [doc unreadableDataSources];
  if ([missing count] != 1 || [missing firstObject] != fileSource)
    XCTFail(@"%@", [NSString stringWithFormat:@"expected Stock to need finding, got %@", missing]);

  [doc setDocumentPath:csv forDataSourceNamed:@"Stock"];
  if ([RDLConnectionProperties(fileSource.connectString)[@"hasheaders"] length] == 0)
    XCTFail(@"%@", [NSString stringWithFormat:@"the options were lost: %@",
                                              fileSource.connectString]);
  [gen readDataFetchingRemote:NO];
  if ([[report dataSetNamed:@"Stock"].rows count] != 2)
    XCTFail(@"%@", @"after being told where the file is, it should read");

  fileSource.connectString = @"https://example.com/stock.csv";
  status = [gen readDataFetchingRemote:NO];
  if ([status rangeOfString:@"remote"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"a remote document should say so: %@", status]);

  [[NSFileManager defaultManager] removeItemAtPath:csv error:NULL];
}

- (void)testSeveralValuesAreGivenInTheDataPane {
  RDLReport *report = [RDLReport emptyReportNamed:@"Kilns"];
  RDLParameter *kilns = [[RDLParameter alloc] init];
  kilns.name = @"Kilns";
  kilns.prompt = @"Which kilns?";
  kilns.dataType = RDLParameterDataTypeString;
  kilns.multiValue = YES;
  for (NSString *code in @[ @"N", @"S", @"E" ])
    [kilns.validValues addObject:[RDLValue literal:code]];
  kilns.validValueLabels[@"N"] = [RDLValue literal:@"North"];
  kilns.validValueLabels[@"S"] = [RDLValue literal:@"South"];
  [kilns.defaultValues addObject:[RDLValue literal:@"N"]];
  RDLParameter *tags = [[RDLParameter alloc] init];
  tags.name = @"Tags";
  tags.prompt = @"Tags";
  tags.dataType = RDLParameterDataTypeString;
  tags.multiValue = YES;
  [tags.defaultValues addObject:[RDLValue literal:@"glaze"]];
  [report.parameters addObjectsFromArray:@[ kilns, tags ]];
  RDLTextbox *joined = [[RDLTextbox alloc] init];
  joined.name = @"Joined";
  joined.value = RDLV(@"=Join(Parameters!Kilns.Value, \"+\") & \"/\" & Join(Parameters!Tags.Value, \"+\")");
  joined.width = 3;
  joined.height = 0.3;
  [report.body.items addObject:joined];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  RDLDataView *pane = [[RDLDataView alloc] initWithFrame:NSMakeRect(0, 0, 240, 600) document:doc];

  NSMutableArray<NSButton *> *boxes = [NSMutableArray array];
  NSTextView *list = nil;
  for (NSView *v in RDLEveryViewUnder(pane)) {
    if ([v isKindOfClass:[NSButton class]])
      [boxes addObject:(NSButton *)v];
    if ([v isKindOfClass:[NSScrollView class]] && [[(NSScrollView *)v documentView] isKindOfClass:[NSTextView class]])
      list = [(NSScrollView *)v documentView];
  }
  if (![[boxes valueForKey:@"title"] isEqualToArray:(@[ @"North", @"South", @"E" ])] || list == nil) {
    XCTFail(@"the pane should offer a box for each kiln and a list for the tags, offers %@ and %@",
            [boxes valueForKey:@"title"], list);
    return;
  }
  if ([boxes[0] state] != NSOnState || [boxes[1] state] != NSOffState || ![[list string] isEqualToString:@"glaze"])
    XCTFail(@"%@", @"the defaults should be ticked and listed");
  [boxes[2] setState:NSOnState];
  [pane severalValuesChanged:boxes[2]];
  [list setString:@"slip\n\n  bisque \n"];
  [pane severalValuesChanged:list];
  if (![doc.multiParamValues[@"Kilns"] isEqualToArray:(@[ @"N", @"E" ])] ||
      ![doc.multiParamValues[@"Tags"] isEqualToArray:(@[ @"slip", @"bisque" ])] || doc.paramValues[@"Kilns"] != nil)
    XCTFail(@"the values should be given as ticked and listed, are %@", doc.multiParamValues);
  RDLParameterValue *given = [[doc parameterValues] valueNamed:@"Kilns"];
  if (![given.value isEqual:(@[ @"N", @"E" ])] || given.problem != RDLParameterProblemUnspecified)
    XCTFail(@"the report should read both kilns, reads %@ (%@)", given.value, given.problemDescription);
  NSString *printed = nil;
  for (RDLLaidOutPage *page in [RDLLayoutEngine pagesForReport:report paramValues:[doc suppliedParameters]])
    for (RDLLaidOutItem *item in page.items)
      if ([item isKindOfClass:[RDLLaidOutTextbox class]])
        printed = [(RDLLaidOutTextbox *)item text];
  if (![printed isEqualToString:@"N+E/slip+bisque"])
    XCTFail(@"the report should print every value given, prints %@", printed);
}

- (void)testWhatReadingNotedIsSaid {
  if ([RDLDesignerWindow openingNotesForReport:[RDLSamples atelierInvoice]] != nil)
    XCTFail(@"%@", @"a sample that reads cleanly has nothing to say");
  NSString *xml = @"<Report xmlns=\"http://schemas.microsoft.com/sqlserver/reporting/2016/01/reportdefinition\">"
                  @"<ReportSections><ReportSection><Body><Height>2in</Height><ReportItems>"
                  @"<GaugePanel Name=\"Dial\"><Top>0in</Top><Left>0in</Left><Height>1in</Height><Width>1in</Width>"
                  @"</GaugePanel></ReportItems></Body><Width>6in</Width><Page/></ReportSection></ReportSections></Report>";
  RDLReport *gauged = [RDLParser reportFromXMLString:xml error:NULL];
  NSString *notes = [RDLDesignerWindow openingNotesForReport:gauged];
  if ([gauged.warnings count] == 0 || ![notes hasPrefix:@"• "] ||
      [notes rangeOfString:@"Dial"].location == NSNotFound)
    XCTFail(@"the gauge kept as a placeholder should be said, notes read %@ from %@", notes, gauged.warnings);
  RDLReport *noisy = [RDLReport emptyReportNamed:@"Noisy"];
  for (NSUInteger i = 0; i < 11; i++)
    [noisy.warnings addObject:[NSString stringWithFormat:@"note %lu", (unsigned long)i]];
  NSString *many = [RDLDesignerWindow openingNotesForReport:noisy];
  if ([[many componentsSeparatedByString:@"\n"] count] != 9 || ![many hasSuffix:@"and 3 more."] ||
      ![many hasPrefix:@"• Note 0"])
    XCTFail(@"eight notes and a count of the rest should be said, reads %@", many);
}

- (void)testADatasetsPropertiesAreSet {
  RDLReport *report = [RDLReport emptyReportNamed:@"Queried"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Kilns";
  [report.dataSources addObject:source];
  RDLDataSet *firings = [[RDLDataSet alloc] init];
  firings.name = @"Firings";
  firings.dataSourceName = @"Kilns";
  firings.commandText = @"select * from firings where region = @Region";
  [report.dataSets addObject:firings];
  RDLParameter *region = [[RDLParameter alloc] init];
  region.name = @"Region";
  region.prompt = @"Region";
  region.dataType = RDLParameterDataTypeString;
  [report.parameters addObject:region];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  NSString *before = [RDLWriter XMLStringFromReport:report];

  RDLDatasetOptionsEditor *panel = [RDLDatasetOptionsEditor editorForDataSet:firings context:ctx];
  [panel addParameter:nil];
  [panel addParameter:nil];
  NSArray<RDLQueryParameter *> *given = panel.options.queryParameters;
  if ([given count] != 2 || ![given[0].name isEqualToString:@"Region"] ||
      ![[given[0].value source] isEqualToString:@"=Parameters!Region.Value"] || [given[1].name length] == 0)
    XCTFail(@"the first should pass the report's parameter, the second be named apart; reads %@",
            [given valueForKey:@"name"]);
  [panel setName:@"REGION" value:@"1" type:RDLParameterDataTypeInteger atRow:1];
  if ([panel apply] || ![[RDLWriter XMLStringFromReport:report] isEqualToString:before])
    XCTFail(@"%@", @"two query parameters of one name should be refused");
  [panel setName:@"Minimum" value:@"1" type:RDLParameterDataTypeInteger atRow:1];
  NSTextField *timeout = [panel valueForKey:@"timeoutField"];
  [timeout setStringValue:@"a minute"];
  if ([panel apply])
    XCTFail(@"%@", @"a timeout that is no number should be refused");
  [timeout setStringValue:@"30"];
  [(NSTextField *)[panel valueForKey:@"collationField"] setStringValue:@"Latin1_General"];
  [(NSPopUpButton *)[panel valueForKey:@"casePop"] selectItemWithTitle:@"Yes"];
  [(NSPopUpButton *)[panel valueForKey:@"accentPop"] selectItemWithTitle:@"No"];
  [(NSPopUpButton *)[panel valueForKey:@"commandTypePop"] selectItemWithTitle:@"Stored procedure"];
  if (![panel apply])
    XCTFail(@"the panel should apply, says %@", [[panel valueForKey:@"messageLabel"] stringValue]);
  if ([firings.queryParameters count] != 2 || firings.queryParameters[1].dataType != RDLParameterDataTypeInteger ||
      firings.timeout != 30 || ![firings.collation isEqualToString:@"Latin1_General"] ||
      firings.caseSensitivity != RDLAutoBooleanTrue || firings.accentSensitivity != RDLAutoBooleanFalse ||
      firings.kanatypeSensitivity != RDLAutoBooleanUnspecified || firings.commandType != RDLCommandTypeStoredProcedure)
    XCTFail(@"%@", @"the dataset should be set as the panel had it, leaving what was not chosen unsaid");
  NSString *after = [RDLWriter XMLStringFromReport:report];
  RDLDataSet *saved = [[RDLParser reportFromXMLString:after error:NULL] dataSetNamed:@"Firings"];
  if ([saved.queryParameters count] != 2 || saved.timeout != 30 || saved.caseSensitivity != RDLAutoBooleanTrue ||
      ![saved.collation isEqualToString:@"Latin1_General"] || saved.commandType != RDLCommandTypeStoredProcedure)
    XCTFail(@"%@", @"the properties should survive a save");
  [ctx.document.undoManager undo];
  if (![[RDLWriter XMLStringFromReport:report] isEqualToString:before])
    XCTFail(@"%@", @"one undo should put the dataset back");
  [ctx.document.undoManager redo];
  if (![[RDLWriter XMLStringFromReport:report] isEqualToString:after])
    XCTFail(@"%@", @"redo should set it again");
  [[RDLDatasetOptionsEditor editorForDataSet:firings context:ctx] apply];
  [ctx.document.undoManager undo];
  if (![[RDLWriter XMLStringFromReport:report] isEqualToString:before])
    XCTFail(@"%@", @"an untouched panel should record nothing");
}

- (void)testTheProblemsPaneListsAndLeadsToWhatIsWrong {
  RDLReport *report = [RDLReport emptyReportNamed:@"Broken"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Inline";
  [report.dataSources addObject:source];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Sales";
  ds.dataSourceName = @"Inline";
  [ds setFieldNames:@[ @"Amount" ]];
  [report.dataSets addObject:ds];
  RDLTextbox *sound = [[RDLTextbox alloc] init];
  sound.name = @"Sound";
  sound.value = RDLV(@"=Sum(Fields!Amount.Value)");
  sound.width = 2;
  sound.height = 0.3;
  RDLTextbox *broken = [[RDLTextbox alloc] init];
  broken.name = @"Broken";
  broken.value = RDLV(@"=Fields!Nope.Value");
  broken.top = 0.5;
  broken.width = 2;
  broken.height = 0.3;
  [report.body.items addObjectsFromArray:@[ sound, broken ]];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLProblemsView *pane = [[RDLProblemsView alloc] initWithFrame:NSMakeRect(0, 0, 260, 300) context:ctx];

  RDLDiagnostic *first = [pane.problems firstObject];
  if ([pane.problems count] == 0 || first.severity != RDLDiagnosticSeverityError ||
      ![first.itemName isEqualToString:@"Broken"] || [pane.status rangeOfString:@"error"].location == NSNotFound)
    XCTFail(@"the field that is not there should be listed first: %@ / %@", pane.status,
            [pane.problems valueForKey:@"message"]);
  NSTableView *table = [pane valueForKey:@"table"];
  if ([table numberOfRows] != (NSInteger)[pane.problems count])
    XCTFail(@"%@", @"the table should show a row for each problem");

  [table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
  [pane rowClicked:table];
  if ([ctx selectedItem] != broken)
    XCTFail(@"choosing the problem should select the text box, selects %@", [ctx selectedItem].name);

  [ctx.editor setValue:RDLV(@"=Sum(Fields!Amount.Value)") forKeyPath:@"value" ofItem:broken];
  [pane check];
  if ([pane.problems count] || [pane.status rangeOfString:@"Nothing"].location == NSNotFound)
    XCTFail(@"a sound report should report nothing, says %@ (%@)", pane.status,
            [pane.problems valueForKey:@"message"]);
  RDLTextbox *late = [[RDLTextbox alloc] init];
  late.name = @"Late";
  late.value = RDLV(@"=Frobnicate(1)");
  late.top = 1;
  late.width = 2;
  late.height = 0.3;
  [report.body.items addObject:late];
  report.language = [RDLValue literal:@"zz-ZZ"];
  [pane check];
  BOOL sawWarningBeforeError = NO, sawWarning = NO;
  for (RDLDiagnostic *d in pane.problems) {
    sawWarning = sawWarning || d.severity == RDLDiagnosticSeverityWarning;
    if (sawWarning && d.severity == RDLDiagnosticSeverityError)
      sawWarningBeforeError = YES;
  }
  if ([pane.problems count] < 2 || sawWarningBeforeError)
    XCTFail(@"errors should come before warnings: %@", [pane.problems valueForKey:@"message"]);
}

// The pane's -setContext: once removed the text view's delegate observation, so Apply and Revert never came on.
- (void)testTypingInTheSourcePaneOffersApplyAndRevert {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:[RDLReport emptyReportNamed:@"Typed"]];
  RDLSourceView *pane = [[RDLSourceView alloc] initWithFrame:NSMakeRect(0, 0, 600, 400) context:ctx];
  pane.live = YES;
  NSTextView *text = [pane valueForKey:@"text"];
  [text setSelectedRange:NSMakeRange(0, 0)];
  [text insertText:@" " replacementRange:NSMakeRange(0, 0)];
  XCTAssertTrue([[pane valueForKey:@"applyButton"] isEnabled], @"typing offers Apply");
  XCTAssertTrue([[pane valueForKey:@"revertButton"] isEnabled], @"and Revert");
}

- (void)testTheSourcePaneReadsBackWhatIsTypedIntoIt {
  RDLReport *report = [RDLReport emptyReportNamed:@"Typed"];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Title";
  box.value = RDLV(@"Before");
  box.width = 2;
  box.height = 0.3;
  [report.body.items addObject:box];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.selection selectItem:box inBandWithKey:@"body"];
  RDLSourceView *pane = [[RDLSourceView alloc] initWithFrame:NSMakeRect(0, 0, 600, 400) context:ctx];

  if ([pane.sourceText length])
    XCTFail(@"%@", @"the source pane wrote the report out before it was shown");
  pane.live = YES;
  if ([pane.sourceText rangeOfString:@"Before"].location == NSNotFound)
    XCTFail(@"the pane should show the report as RDL, shows %@", pane.sourceText);

  NSString *edited = [pane.sourceText stringByReplacingOccurrencesOfString:@"Before" withString:@"After"];
  pane.sourceText = edited;
  if (!pane.isEdited || [pane.status length] == 0)
    XCTFail(@"typing should leave the pane edited, says %@", pane.status);

  // The old report's selection does not survive into the new one.
  if (![pane apply:nil])
    XCTFail(@"%@ should have applied: %@", @"the edited source", pane.status);
  RDLTextbox *now = (RDLTextbox *)[ctx.report.body.items firstObject];
  if (![now.value.source isEqualToString:@"After"])
    XCTFail(@"the report should hold what was typed, holds %@", now.value);
  if (ctx.selectedItem == box)
    XCTFail(@"%@", @"the selection is still holding an item from the report that was replaced");
  if (pane.isEdited)
    XCTFail(@"%@", @"the pane should be following the report again once applied");

  [[ctx.document undoManager] undo];
  RDLTextbox *back = (RDLTextbox *)[ctx.report.body.items firstObject];
  if (![back.value.source isEqualToString:@"Before"])
    XCTFail(@"undo should put the report back, holds %@", back.value);
  if ([pane.sourceText rangeOfString:@"Before"].location == NSNotFound)
    XCTFail(@"the pane should follow the report back, shows %@", pane.sourceText);
  [[ctx.document undoManager] redo];
  if (![[[(RDLTextbox *)[ctx.report.body.items firstObject] value] source] isEqualToString:@"After"])
    XCTFail(@"%@", @"redo should apply the edit again");

  NSString *good = pane.sourceText;
  pane.sourceText = @"<Report><Body>";
  if ([pane apply:nil])
    XCTFail(@"%@", @"half a document should not have applied");
  if ([pane.status length] == 0)
    XCTFail(@"%@", @"the pane should say why the text would not parse");
  if (![[[(RDLTextbox *)[ctx.report.body.items firstObject] value] source] isEqualToString:@"After"])
    XCTFail(@"%@", @"the report should be untouched by text that does not parse");

  [pane revert:nil];
  if (pane.isEdited || ![pane.sourceText isEqualToString:good])
    XCTFail(@"%@", @"reverting should hand the pane back to the report");

  [[ctx.document undoManager] removeAllActions];
  pane.sourceText = good;
  if (![pane apply:nil] || [[ctx.document undoManager] canUndo])
    XCTFail(@"%@", @"applying the report as it stands should record nothing");
}

- (void)testTheOutlineReordersByDragging {
  RDLReport *report = [RDLReport emptyReportNamed:@"Outlined"];
  RDLRectangle *box = [[RDLRectangle alloc] init];
  box.name = @"Box";
  box.width = 3;
  box.height = 2;
  RDLTextbox *first = [[RDLTextbox alloc] init];
  first.name = @"First";
  first.width = 1;
  first.height = 0.3;
  RDLTextbox *second = [[RDLTextbox alloc] init];
  second.name = @"Second";
  second.top = 0.5;
  second.width = 1;
  second.height = 0.3;
  [report.body.items addObjectsFromArray:@[ box, first, second ]];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  NSOutlineView *outline = [[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 220, 400)];
  NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"name"];
  [outline addTableColumn:column];
  [outline setOutlineTableColumn:column];
  RDLOutlineDataSource *source = [[RDLOutlineDataSource alloc] initWithOutlineView:outline context:ctx];
  [source reload];

  id root = [source outlineView:outline child:0 ofItem:nil];
  id bodyNode = nil, boxNode = nil, firstNode = nil, secondNode = nil;
  for (NSInteger i = 0; i < [source outlineView:outline numberOfChildrenOfItem:root]; i++) {
    id band = [source outlineView:outline child:i ofItem:root];
    if ([[band valueForKey:@"bandKey"] isEqualToString:@"body"])
      bodyNode = band;
  }
  for (NSInteger i = 0; i < [source outlineView:outline numberOfChildrenOfItem:bodyNode]; i++) {
    id node = [source outlineView:outline child:i ofItem:bodyNode];
    id item = [node valueForKey:@"item"];
    if (item == box)
      boxNode = node;
    else if (item == first)
      firstNode = node;
    else if (item == second)
      secondNode = node;
  }
  if (bodyNode == nil || boxNode == nil || firstNode == nil || secondNode == nil) {
    XCTFail(@"%@", @"the outline should have a node for the body and for each item in it");
    return;
  }

  NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
  if (![source outlineView:outline writeItems:@[ secondNode ] toPasteboard:board])
    XCTFail(@"%@", @"an item's row should be draggable");
  if ([source outlineView:outline validateDrop:nil proposedItem:boxNode proposedChildIndex:0] !=
      NSDragOperationMove)
    XCTFail(@"%@", @"a rectangle should take a dropped item");
  if ([source outlineView:outline validateDrop:nil proposedItem:boxNode
            proposedChildIndex:NSOutlineViewDropOnItemIndex] != NSDragOperationNone)
    XCTFail(@"%@", @"a drop onto a row rather than between two is not a move");
  [source outlineView:outline acceptDrop:nil item:boxNode childIndex:0];
  if ([report.body.items count] != 2 || [box.items count] != 1 || box.items[0] != second)
    XCTFail(@"the text box should have moved into the rectangle: body %lu, box %lu",
            (unsigned long)[report.body.items count], (unsigned long)[box.items count]);
  [ctx.document.undoManager undo];
  if ([report.body.items count] != 3 || [box.items count] != 0)
    XCTFail(@"%@", @"one undo should put it back in the body");

  [source reload];
  [source outlineView:outline writeItems:@[ firstNode ] toPasteboard:board];
  [source outlineView:outline acceptDrop:nil item:bodyNode childIndex:3];
  if ([report.body.items lastObject] != first)
    XCTFail(@"the first should now be last: %@", [report.body.items valueForKey:@"name"]);

  [source reload];
  [source outlineView:outline writeItems:@[ boxNode ] toPasteboard:board];
  if ([source outlineView:outline validateDrop:nil proposedItem:boxNode proposedChildIndex:0] !=
      NSDragOperationNone)
    XCTFail(@"%@", @"a rectangle should not take itself");
  // A rectangle inside itself is a rectangle out of the report.
  if ([ctx.editor moveItem:box into:box.items bandKey:@"body" atIndex:0] ||
      [report.body.items indexOfObjectIdenticalTo:box] == NSNotFound)
    XCTFail(@"%@", @"the editor should refuse to put a rectangle inside itself");
  RDLRectangle *inside = [[RDLRectangle alloc] init];
  inside.name = @"Inside";
  inside.width = 1;
  inside.height = 0.3;
  [box.items addObject:inside];
  if ([ctx.editor moveItem:box into:inside.items bandKey:@"body" atIndex:0])
    XCTFail(@"%@", @"nor inside something it holds");
}

- (void)testAParameterAppliesToWhatTheGeneratorRenders {
  RDLReport *report = [RDLSamples harborManifest];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  RDLGeneratorWindow *gen = [[RDLGeneratorWindow alloc] initWithDocument:doc];
  if ([gen window] == nil) {
    XCTFail(@"%@", @"the generator window did not load");
    return;
  }
  RDLDataView *inputs = [gen valueForKey:@"dataView"];
  NSPopUpButton *season = nil;
  for (NSView *v in RDLEveryViewUnder(inputs))
    if ([v isKindOfClass:[NSPopUpButton class]])
      season = (NSPopUpButton *)v;
  if (season == nil) {
    XCTFail(@"%@", @"the manifest asks for a season, so the pane should offer it");
    return;
  }
  [season selectItemWithTitle:@"Autumn 2026"];
  [inputs paramChanged:season];
  if (![doc.paramValues[@"Season"] isEqualToString:@"Autumn 2026"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the value did not apply: %@", doc.paramValues]);

  BOOL printed = NO;
  for (RDLLaidOutPage *page in [RDLLayoutEngine pagesForReport:report
                                                   paramValues:doc.paramValues])
    for (RDLLaidOutItem *item in page.items)
      if ([item isKindOfClass:[RDLLaidOutTextbox class]] &&
          [[(RDLLaidOutTextbox *)item text] isEqualToString:@"Autumn 2026"])
        printed = YES;
  if (!printed) {
    NSMutableArray *texts = [NSMutableArray array];
    for (RDLLaidOutPage *page in [RDLLayoutEngine pagesForReport:report
                                                     paramValues:doc.paramValues])
      for (RDLLaidOutItem *item in page.items)
        if ([item isKindOfClass:[RDLLaidOutTextbox class]])
          [texts addObject:[(RDLLaidOutTextbox *)item text] ?: @""];
    XCTFail(@"%@", [NSString stringWithFormat:@"rendered with %@: %@", doc.paramValues,
                                              [texts componentsJoinedByString:@" | "]]);
  }
}

- (void)testParametersAreAskedForAsTheReportAsks {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asked"];
  RDLParameter *culture = [[RDLParameter alloc] init];
  culture.name = @"Culture";
  culture.prompt = @"Which culture?";
  culture.dataType = RDLParameterDataTypeString;
  culture.defaultValue = [RDLValue literal:@"en-US"];
  [culture.validValues addObjectsFromArray:@[ [RDLValue literal:@"en-US"],
                                              [RDLValue literal:@"de-DE"] ]];
  [report.parameters addObject:culture];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  RDLDataView *pane = [[RDLDataView alloc] initWithFrame:NSMakeRect(0, 0, 260, 400)
                                                document:doc];
  [pane reload];

  NSPopUpButton *chooser = nil;
  BOOL askedByPrompt = NO;
  NSArray *stack = RDLEveryViewUnder(pane);
  for (NSView *v in stack) {
    if ([v isKindOfClass:[NSPopUpButton class]])
      chooser = (NSPopUpButton *)v;
    else if ([v isKindOfClass:[NSTextField class]] &&
             [[(NSTextField *)v stringValue] isEqualToString:@"Which culture?"])
      askedByPrompt = YES;
  }
  if (!askedByPrompt)
    XCTFail(@"%@", @"a parameter with a prompt should be asked for by it");
  if (chooser == nil || [chooser numberOfItems] != 2) {
    XCTFail(@"%@", @"a parameter that lists what it accepts is chosen from, not typed into");
    return;
  }
  if (![[chooser titleOfSelectedItem] isEqualToString:@"en-US"])
    XCTFail(@"%@", [NSString stringWithFormat:@"started on %@", [chooser titleOfSelectedItem]]);
  [chooser selectItemWithTitle:@"de-DE"];
  [pane paramChanged:chooser];
  if (![doc.paramValues[@"Culture"] isEqualToString:@"de-DE"])
    XCTFail(@"%@", [NSString stringWithFormat:@"parameter values: %@", doc.paramValues]);
  // This pane once rebuilt itself on the data change, destroying the popup mid-click.
  BOOL sameChooser = NO;
  for (NSView *v in RDLEveryViewUnder(pane))
    if (v == chooser)
      sameChooser = YES;
  if (!sameChooser)
    XCTFail(@"%@", @"the pane rebuilt itself around the control being used");
  if (![[chooser titleOfSelectedItem] isEqualToString:@"de-DE"])
    XCTFail(@"%@", @"the choice should still be showing after it was applied");

  RDLParameter *title = [[RDLParameter alloc] init];
  title.name = @"Title";
  title.prompt = @"Title";
  title.dataType = RDLParameterDataTypeString;
  title.defaultValue = [RDLValue literal:@"Untitled"];
  [report.parameters addObject:title];
  [pane reload];
  NSTextField *typed = nil;
  for (NSView *v in RDLEveryViewUnder(pane))
    if ([v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable])
      typed = (NSTextField *)v;
  if (typed == nil) {
    XCTFail(@"%@", @"a parameter with no list of values is typed into");
    return;
  }
  [typed setStringValue:@"Harbor"];
  [pane controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification
                                                           object:typed]];
  if (![doc.paramValues[@"Title"] isEqualToString:@"Harbor"])
    XCTFail(@"%@", [NSString stringWithFormat:@"typing should apply: %@", doc.paramValues]);
}

- (void)testParametersAreDefinedInTheirOwnNavigator {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asks"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterNavigator *nav =
      [[RDLParameterNavigator alloc] initWithFrame:NSMakeRect(0, 0, 220, 200) context:ctx];
  RDLParameterInspectorView *inspector =
      [[RDLParameterInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 280, 400) context:ctx];

  [nav addParameter:nil];
  RDLParameter *p = nav.selectedParameter;
  if (p == nil || [report.parameters count] != 1) {
    XCTFail(@"%@", @"the navigator should have added a parameter and selected it");
    return;
  }
  if (![p.name isEqualToString:@"Parameter1"] || p.dataType != RDLParameterDataTypeString)
    XCTFail(@"%@", [NSString stringWithFormat:@"a new parameter is %@ (%ld)", p.name,
                                              (long)p.dataType]);

  [inspector showParameter:p];
  NSTextField *nameField = [inspector valueForKey:@"nameField"];
  NSTextField *promptField = [inspector valueForKey:@"promptField"];
  NSPopUpButton *typePop = [inspector valueForKey:@"typePop"];
  NSButton *multiCheck = [inspector valueForKey:@"multiCheck"];
  NSTextField *defaultField = [inspector valueForKey:@"defaultField"];
  NSTextView *validText = [inspector valueForKey:@"validText"];

  [nameField setStringValue:@"Culture"];
  [inspector rename:nameField];
  if (![p.name isEqualToString:@"Culture"])
    XCTFail(@"%@", @"the parameter should have been renamed");

  [promptField setStringValue:@"Which culture?"];
  [typePop selectItemWithTitle:@"String"];
  [multiCheck setState:NSOnState];
  [defaultField setStringValue:@"=User!Language"];
  [inspector changed:promptField];
  [inspector setValidValues:@[ [RDLValue literal:@"en-US"], [RDLValue literal:@"de-DE"] ]
                     labels:@[ [NSNull null], [RDLValue literal:@"German"] ]];
  if ([validText isEditable] || [[validText string] rangeOfString:@"de-DE — German"].location == NSNotFound)
    XCTFail(@"the pane should list what it accepts with the labels, not take typing: %@", [validText string]);

  if (![p.prompt isEqualToString:@"Which culture?"] || !p.multiValue)
    XCTFail(@"%@", @"prompt and multi-value should have been written through");
  if (![p.defaultValue isExpression] ||
      ![[p.defaultValue source] isEqualToString:@"=User!Language"])
    XCTFail(@"%@", [NSString stringWithFormat:@"default: %@", [p.defaultValue source]]);
  if ([p.validValues count] != 2 || ![[p.validValues[1] source] isEqualToString:@"de-DE"] ||
      ![[[p labelForValidValue:@"de-DE"] source] isEqualToString:@"German"] || [p labelForValidValue:@"en-US"])
    XCTFail(@"%@", [NSString stringWithFormat:@"accepts: %@ labelled %@", p.validValues, p.validValueLabels]);

  [ctx.document.undoManager undo];
  if ([p.validValues count] != 0 || [p.validValueLabels count] != 0)
    XCTFail(@"%@", @"undo should take back the values it accepts, and their labels");

  [nav removeParameter:nil];
  if ([report.parameters count] != 0)
    XCTFail(@"%@", @"the parameter should be gone");
  [ctx.document.undoManager undo];
  if ([report.parameters count] != 1)
    XCTFail(@"%@", @"undo should put it back");
}

- (void)testAParametersListsAndFlagsAreEdited {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asks"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterInspectorView *inspector =
      [[RDLParameterInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 280, 400) context:ctx];
  RDLParameter *p = [[RDLParameter alloc] init];
  p.name = @"Kilns";
  p.prompt = @"Which kilns?";
  p.dataType = RDLParameterDataTypeString;
  [ctx.editor addParameter:p];
  [inspector showParameter:p];
  NSButton *hidden = [inspector valueForKey:@"hiddenCheck"];
  NSButton *blank = [inspector valueForKey:@"allowBlankCheck"];
  NSButton *several = [inspector valueForKey:@"multiCheck"];
  NSTextField *defaultField = [inspector valueForKey:@"defaultField"];
  NSButton *defaults = [inspector valueForKey:@"defaultsButton"];
  if (![blank isEnabled] || [defaults isEnabled] || ![defaultField isEnabled])
    XCTFail(@"%@", @"a String parameter of one value allows a blank and has one default");
  [hidden setState:NSOnState];
  [blank setState:NSOnState];
  [several setState:NSOnState];
  [inspector changed:several];
  if (!p.hidden || !p.allowBlank || !p.multiValue || [defaultField isEnabled] || ![defaults isEnabled])
    XCTFail(@"%@", @"the flags should be set, and the defaults become a list");

  RDLValueListEditor *list = [RDLValueListEditor editorForValues:p.defaultValues
                                                           title:nil
                                                         heading:nil
                                                         context:RDLExpressionContextText
                                                          report:report];
  [list addValue:nil];
  [list setText:@"North" atRow:0];
  [list addValue:nil];
  [list setText:@"South" atRow:1];
  [ctx.editor setValue:[list.values mutableCopy] forKeyPath:@"defaultValues" ofParameter:p];
  [inspector showParameter:p];
  if (![[defaultField stringValue] isEqualToString:@"North, South"])
    XCTFail(@"the field should sum up the defaults, says %@", [defaultField stringValue]);
  [hidden setState:NSOffState];
  [inspector changed:hidden];
  if ([p.defaultValues count] != 2 || p.hidden)
    XCTFail(@"the defaults should be left as the list had them, not %@", [p.defaultValues valueForKey:@"source"]);

  RDLValueListEditor *accepts = [RDLValueListEditor editorForValues:@[]
                                                             labels:@[]
                                                              title:nil
                                                            heading:nil
                                                            context:RDLExpressionContextText
                                                             report:report];
  if ([[accepts valueForKey:@"table"] numberOfColumns] != 2)
    XCTFail(@"%@", @"a labelled list should have a label column");
  [accepts addValue:nil];
  [accepts setText:@"N" atRow:0];
  [accepts setLabel:@"North" atRow:0];
  [accepts addValue:nil];
  [accepts setLabel:@"Nowhere" atRow:1];
  [accepts addValue:nil];
  [accepts setText:@"S" atRow:2];
  if ([accepts.values count] != 2 || [accepts.labels count] != 2 || accepts.labels[1] != [NSNull null] ||
      ![[(RDLValue *)accepts.labels[0] source] isEqualToString:@"North"])
    XCTFail(@"the values and labels should be in step, read %@ / %@", [accepts.values valueForKey:@"source"],
            accepts.labels);
  [inspector setValidValues:accepts.values labels:accepts.labels];
  NSPopUpButton *typePop = [inspector valueForKey:@"typePop"];
  [typePop selectItemWithTitle:@"Integer"];
  [inspector changed:typePop];
  if ([blank isEnabled])
    XCTFail(@"%@", @"only a String parameter allows a blank");
  [typePop selectItemWithTitle:@"String"];
  [inspector changed:typePop];

  RDLReport *back = [RDLParser reportFromXMLString:[RDLWriter XMLStringFromReport:report] error:NULL];
  RDLParameter *saved = [back parameterNamed:@"Kilns"];
  if (saved.hidden || !saved.allowBlank || !saved.multiValue ||
      ![[saved.defaultValues valueForKey:@"source"] isEqualToArray:@[ @"North", @"South" ]] ||
      ![[[saved labelForValidValue:@"N"] source] isEqualToString:@"North"] || [saved labelForValidValue:@"S"] ||
      [saved.validValues count] != 2)
    XCTFail(@"%@", @"the settings and lists should survive a save");
}

- (void)testParametersAreReordered {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asks"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterNavigator *nav =
      [[RDLParameterNavigator alloc] initWithFrame:NSMakeRect(0, 0, 220, 200) context:ctx];
  [nav addParameter:nil];
  [nav addParameter:nil];
  [nav addParameter:nil];
  NSArray<NSString *> *(^names)(void) = ^{
    return (NSArray<NSString *> *)[report.parameters valueForKey:@"name"];
  };
  NSButton *up = [nav valueForKey:@"upButton"];
  NSButton *down = [nav valueForKey:@"downButton"];
  if (![up isEnabled] || [down isEnabled])
    XCTFail(@"%@", @"the last parameter can move up and not down");
  [nav moveParameterUp:nil];
  [nav moveParameterUp:nil];
  NSArray *moved = @[ @"Parameter3", @"Parameter1", @"Parameter2" ];
  if (![names() isEqualToArray:moved] || nav.selectedParameter != report.parameters[0] || [up isEnabled])
    XCTFail(@"the third should be first and still chosen, reads %@", names());
  [nav moveParameterUp:nil];
  if (![names() isEqualToArray:moved])
    XCTFail(@"%@", @"the first goes no higher");
  [ctx.document.undoManager undo];
  if (![names() isEqualToArray:(@[ @"Parameter1", @"Parameter3", @"Parameter2" ])])
    XCTFail(@"one undo should take back one move, reads %@", names());
  [ctx.editor removeParameter:report.parameters[1]];
  [ctx.document.undoManager undo];
  if (![names() isEqualToArray:(@[ @"Parameter1", @"Parameter3", @"Parameter2" ])])
    XCTFail(@"a removed parameter should come back to its place, reads %@", names());
}

// A parameter's cell in the prompt grid follows it through a rename and goes with it, undoably.
- (void)testAParametersCellFollowsItsRenameAndRemoval {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asks"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameter *p = [report newParameter];
  [ctx.editor addParameter:p];
  RDLParameterLayout *layout = [report placedParameterLayout];
  [layout moveParameterNamed:p.name toColumn:2 row:1];
  [ctx.editor setParameterLayout:layout];
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:2 row:1], p.name);
  [ctx.editor setValue:@"Kiln" forKeyPath:@"name" ofParameter:p];
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:2 row:1], @"Kiln");
  [ctx.document.undoManager undo];
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:2 row:1], @"Parameter1");
  [ctx.editor removeParameter:p];
  XCTAssertNil([report.parameterLayout cellOfParameterNamed:@"Parameter1"]);
  [ctx.document.undoManager undo];
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:2 row:1], @"Parameter1");
  [ctx.document.undoManager undo];
  XCTAssertEqualObjects([[report placedParameterLayout] parameterNameAtColumn:0 row:0], @"Parameter1",
                        @"undoing the arrangement puts it back in the first free cell");
}

static RDLReport *RDLReportAskingTwo(void) {
  RDLReport *report = [RDLReport emptyReportNamed:@"Asks"];
  for (NSString *name in @[ @"From", @"To" ]) {
    RDLParameter *p = [report newParameter];
    p.name = name;
    p.prompt = name;
    [report.parameters addObject:p];
  }
  return report;
}

// The pane's XIB: the grid, its menu and its delegate all connected.
- (void)testTheParametersPaneLoadsConnected {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:RDLReportAskingTwo()];
  RDLParameterLayoutPane *pane = [[RDLParameterLayoutPane alloc] initWithFrame:NSMakeRect(0, 0, 700, 80) context:ctx];
  XCTAssertNotNil(pane);
  RDLParameterGridView *grid = pane.grid;
  XCTAssertNotNil(grid);
  XCTAssertEqual((id)grid.delegate, (id)pane);
  XCTAssertNotNil([pane valueForKey:@"gridScroll"]);
  XCTAssertNotNil([pane valueForKey:@"headingLabel"]);
  NSMenu *menu = [grid menu];
  XCTAssertGreaterThanOrEqual([[menu itemArray] count], 9u);
  for (NSMenuItem *item in [menu itemArray])
    if (![item isSeparatorItem]) {
      XCTAssertEqual([item target], (id)pane, @"%@", [item title]);
      XCTAssertTrue([pane respondsToSelector:[item action]], @"%@", [item title]);
    }
  XCTAssertEqual(grid.layout.numberOfColumns, 4u);
  XCTAssertEqualObjects([grid.layout parameterNameAtColumn:1 row:0], @"To");
  NSUInteger column = 0, row = 0;
  XCTAssertTrue([grid getColumn:&column row:&row atPoint:NSMakePoint(NSMidX([grid rectOfColumn:3 row:1]), NSMidY([grid rectOfColumn:3 row:1]))]);
  XCTAssertEqual(column, 3u);
  XCTAssertEqual(row, 1u);
  XCTAssertFalse([grid getColumn:&column row:&row atPoint:NSMakePoint(-1, 2)]);
}

// Report Builder's pane commands, each one undoable step on the report's layout.
- (void)testTheParametersPaneArrangesTheGrid {
  RDLReport *report = RDLReportAskingTwo();
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterLayoutPane *pane = [[RDLParameterLayoutPane alloc] initWithFrame:NSMakeRect(0, 0, 700, 80) context:ctx];
  RDLParameterGridView *grid = pane.grid;
  NSMenuItem *deleteRow = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(deleteRow:) keyEquivalent:@""];
  NSMenuItem *deleteParameter = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(deleteParameter:) keyEquivalent:@""];

  [grid selectColumn:0 row:0];
  XCTAssertFalse([pane validateMenuItem:deleteRow], @"a row with a prompt stays");
  XCTAssertTrue([pane validateMenuItem:deleteParameter]);
  [pane insertColumnLeft:nil];
  XCTAssertEqual(report.parameterLayout.numberOfColumns, 5u);
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:1 row:0], @"From");
  XCTAssertEqualObjects([grid.layout parameterNameAtColumn:1 row:0], @"From", @"the grid shows the change");
  [ctx.document.undoManager undo];
  XCTAssertEqualObjects([[report placedParameterLayout] parameterNameAtColumn:0 row:0], @"From");

  [grid selectColumn:0 row:1];
  XCTAssertTrue([pane validateMenuItem:deleteRow]);
  XCTAssertFalse([pane validateMenuItem:deleteParameter], @"the cell is empty");
  [grid.delegate parameterGrid:grid moveParameterNamed:@"To" toColumn:3 row:1];
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:3 row:1], @"To");
  [grid.delegate parameterGrid:grid moveParameterNamed:@"From" toColumn:3 row:1];
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:3 row:1], @"To", @"a taken cell refuses the drop");

  [grid selectColumn:2 row:1];
  [pane addParameter:nil];
  XCTAssertEqual([report.parameters count], 3u);
  RDLParameter *added = [report.parameters lastObject];
  XCTAssertEqualObjects([report.parameterLayout parameterNameAtColumn:2 row:1], added.name, @"added in the cell chosen");
  XCTAssertEqual(ctx.selection.parameter, added, @"and shown in the inspector");
  XCTAssertEqualObjects([ctx.document.undoManager undoActionName], @"Add Parameter");
  [ctx.document.undoManager undo];
  XCTAssertEqual([report.parameters count], 2u, @"one step takes it back");
  XCTAssertNil([report.parameterLayout cellOfParameterNamed:added.name]);
}

// It sits over the canvas, as in Report Builder, and View > Parameters shuts it.
- (void)testTheParametersPaneSitsOverTheCanvas {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:RDLReportAskingTwo()];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  [[wc window] orderFront:nil];
  [[wc window] setFrame:NSMakeRect(60, 60, 1100, 900) display:YES];
  NSView *area = [wc valueForKey:@"canvasArea"], *host = [wc valueForKey:@"parameterPaneHost"];
  NSScrollView *canvas = [wc valueForKey:@"canvasScroll"];
  XCTAssertTrue([wc parametersPaneIsShowing]);
  XCTAssertEqual([host superview], area);
  XCTAssertEqualWithAccuracy(NSMaxY([host frame]), NSMaxY([area bounds]), 0.5, @"at the top");
  XCTAssertEqualWithAccuracy(NSHeight([host frame]) + NSHeight([canvas frame]), NSHeight([area bounds]), 0.5);
  CGFloat was = NSHeight([host frame]);
  XCTAssertGreaterThan(was, 40);

  RDLParameterLayout *layout = [ctx.report placedParameterLayout];
  [layout insertRowAtIndex:2];
  [ctx.editor setParameterLayout:layout];
  XCTAssertGreaterThan(NSHeight([host frame]), was, @"a row more, a taller pane");

  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Parameters" action:@selector(toggleParametersPane:) keyEquivalent:@""];
  XCTAssertTrue([wc validateMenuItem:item]);
  XCTAssertEqual([item state], NSOnState);
  [wc toggleParametersPane:nil];
  XCTAssertFalse([wc parametersPaneIsShowing]);
  XCTAssertTrue([host isHidden]);
  XCTAssertEqualWithAccuracy(NSHeight([canvas frame]), NSHeight([area bounds]), 0.5, @"the canvas takes its room");
  [wc validateMenuItem:item];
  XCTAssertEqual([item state], NSOffState);
  [wc toggleParametersPane:nil];
  XCTAssertTrue([wc parametersPaneIsShowing]);
  [[wc window] orderOut:nil];
}

- (void)testChoosingAParameterShowsItInTheInspector {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  RDLParameterInspectorView *inspector = [wc valueForKey:@"parameterInspector"];
  RDLParameterNavigator *nav = [wc valueForKey:@"parameterNavigator"];
  NSTabView *attributes = [wc valueForKey:@"attributeTabView"];
  RDLParameter *first = [report.parameters firstObject];
  if (first == nil) {
    XCTFail(@"%@", @"the invoice sample should have parameters");
    return;
  }

  [wc parameterNavigator:nav didSelectParameter:first];
  if (ctx.selection.scope != RDLSelectionScopeParameter || ctx.selection.parameter != first)
    XCTFail(@"%@", @"choosing a parameter in the navigator is what selects it");
  if (inspector.parameter != first)
    XCTFail(@"%@", @"the inspector should be showing the chosen parameter");
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 2)
    XCTFail(@"%@", @"the attributes pane should have swapped to the parameter");

  [ctx.selection selectItem:[report.body.items firstObject] inBandWithKey:@"body"];
  [wc syncInspectorToSelection];
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 0)
    XCTFail(@"%@", @"an element chosen on the canvas takes the inspector back");

  // On GNUstep a pane still live drew its text view over another's settings.
  RDLFieldInspectorView *fields = [wc valueForKey:@"fieldInspector"];
  RDLDataSet *ds = [report.dataSets firstObject];
  [wc parameterNavigator:nav didSelectParameter:first];
  if (fields.field != nil || ![fields isHidden])
    XCTFail(@"%@", @"choosing a parameter should empty and hide the field inspector");

  [wc datasetFieldsView:[wc valueForKey:@"datasetFields"] didSelectField:[[ds fields] firstObject]];
  if (ctx.selection.scope != RDLSelectionScopeDatasetField ||
      ctx.selection.datasetField != [[ds fields] firstObject])
    XCTFail(@"%@", @"choosing a field in the pane is what selects it");
  if (inspector.parameter != nil || ![inspector isHidden])
    XCTFail(@"%@", @"choosing a dataset field should empty and hide the parameter inspector");
  if ([fields isHidden] || fields.field == nil)
    XCTFail(@"%@", @"and show the field's own settings");
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"with the dataset field pane in front");
}

// An outline view maps no key to a command on its own.
- (void)testAPageHeaderIsDeletedAndComesBack {
  RDLReport *report = [RDLReport emptyReportNamed:@"Headed"];
  report.pageHeader.height = 0.5;
  RDLTextbox *stamp = [[RDLTextbox alloc] init];
  stamp.name = @"Stamp";
  stamp.value = RDLV(@"Quarterly");
  stamp.left = 0.5;
  stamp.top = 0.1;
  stamp.width = 2;
  stamp.height = 0.25;
  [report.pageHeader.items addObject:stamp];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  if ([[RDLWriter XMLStringFromReport:report] rangeOfString:@"<PageHeader>"].location == NSNotFound) {
    XCTFail(@"%@", @"the report should start with a page header in it");
    return;
  }
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  if (![[wc valueForKey:@"outline"] isKindOfClass:[RDLOutlineView class]])
    XCTFail(@"%@", @"the outline should be the one that answers the delete keys");
  if (!RDLIsDeleteKeyEvent(RDLKeyDownEventForWindowTests(NSDeleteFunctionKey)) ||
      !RDLIsDeleteKeyEvent(RDLKeyDownEventForWindowTests(NSBackspaceCharacter)) ||
      RDLIsDeleteKeyEvent(RDLKeyDownEventForWindowTests('q')))
    XCTFail(@"%@", @"both delete keys mean delete, and q does not");

  [ctx.selection selectBandWithKey:@"pageHeader"];
  [ctx deleteSelectedItem];
  if ([report.pageHeader.items count] != 0 || report.pageHeader.height != 0)
    XCTFail(@"deleting the header should empty it and take its height: %lu items, %g high",
            (unsigned long)[report.pageHeader.items count], report.pageHeader.height);
  if ([[RDLWriter XMLStringFromReport:report] rangeOfString:@"<PageHeader>"].location != NSNotFound)
    XCTFail(@"%@", @"a band with no height and nothing in it is not written");

  [[ctx.document undoManager] undo];
  if ([report.pageHeader.items count] != 1 || report.pageHeader.height != 0.5)
    XCTFail(@"undo should put the header back as it was: %lu items, %g high",
            (unsigned long)[report.pageHeader.items count], report.pageHeader.height);

  [ctx.selection selectBandWithKey:@"body"];
  NSUInteger was = [report.body.items count];
  [ctx deleteSelectedItem];
  if ([report.body.items count] != was)
    XCTFail(@"%@", @"the body cannot be deleted");
}

- (void)testToggleGridSaysWhetherTheGridIsOn {
  RDLAppDelegate *app = [[RDLAppDelegate alloc] init];
  RDLDocument *doc = [app openDocumentWithReport:[RDLReport emptyReportNamed:@"Gridded"]];
  [doc showWindows];
  [[[[doc windowControllers] firstObject] window] makeKeyAndOrderFront:nil];
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Toggle Grid"
                                                action:@selector(toggleGrid:)
                                         keyEquivalent:@""];
  [app validateMenuItem:item];
  if ([item state] != NSOnState)
    XCTFail(@"%@", @"a new report shows its grid, so the item is ticked");
  [app toggleGrid:nil];
  [app validateMenuItem:item];
  if ([item state] != NSOffState)
    XCTFail(@"%@", @"and unticked once the grid is off");
  [doc close];
}

// The control lists only some zooms, so stepping by a tenth often showed no change.
- (void)testZoomingStepsThroughWhatTheControlLists {
  RDLReport *report = [RDLReport emptyReportNamed:@"Zoomed"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSPopUpButton *pop = [wc valueForKey:@"zoomPop"];
  NSMutableArray<NSNumber *> *listed = [NSMutableArray array];
  for (NSInteger i = 0; i < [pop numberOfItems]; i++)
    [listed addObject:@([[[[pop itemAtIndex:i] title] stringByReplacingOccurrencesOfString:@"%"
                                                                               withString:@""]
                            doubleValue] /
                        100.0)];
  if (![listed isEqualToArray:RDLZoomStops()])
    XCTFail(@"the control should list the steps: %@ against %@", listed, RDLZoomStops());

  ctx.zoom = 1.0;
  for (NSNumber *stop in RDLZoomStops()) {
    if ([stop doubleValue] <= 1.0)
      continue;
    [ctx zoomIn];
    if (fabs(ctx.zoom - [stop doubleValue]) > 0.001) {
      XCTFail(@"zooming in should go to %@, went to %g", stop, ctx.zoom);
      return;
    }
    [wc syncZoomControl];
    if (fabs([[[pop titleOfSelectedItem] stringByReplacingOccurrencesOfString:@"%"
                                                                   withString:@""] doubleValue] /
                 100.0 -
             ctx.zoom) > 0.001)
      XCTFail(@"the control should show %g, shows %@", ctx.zoom, [pop titleOfSelectedItem]);
  }
  [ctx zoomIn];
  if (fabs(ctx.zoom - RDLMaximumZoom) > 0.001)
    XCTFail(@"%@", @"there is nothing past the largest zoom");
  for (NSUInteger i = 0; i < 20; i++)
    [ctx zoomOut];
  if (fabs(ctx.zoom - RDLMinimumZoom) > 0.001)
    XCTFail(@"%@", @"nor below the smallest");
}

- (void)testOpeningASampleOpensADocumentAndDoesNotRunIt {
  RDLAppDelegate *app = [[RDLAppDelegate alloc] init];
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"A sample" action:NULL keyEquivalent:@""];
  NSUInteger which = [[RDLSamples catalog] indexOfObjectPassingTest:
      ^BOOL(NSDictionary *entry, NSUInteger idx, BOOL *stop) {
        RDL_UNUSED(idx);
        RDL_UNUSED(stop);
        return [entry[@"id"] isEqualToString:@"manifest"];
      }];
  [item setTag:(NSInteger)which];

  [app openSample:item];
  RDLDocument *doc = (RDLDocument *)
      [[[NSDocumentController sharedDocumentController] documents] lastObject];
  if (![doc isKindOfClass:[RDLDocument class]]) {
    XCTFail(@"%@", @"a sample opens as a document");
    return;
  }
  if (![doc.report.name isEqualToString:@"Harbor Manifest"])
    XCTFail(@"%@", [NSString stringWithFormat:@"loaded %@", doc.report.name]);
  if (app.generator != nil)
    XCTFail(@"%@", @"opening a sample should not start the generator");
  BOOL edits = NO;
  for (NSWindowController *wc in [doc windowControllers])
    if ([wc isKindOfClass:[RDLDesignerWindow class]])
      edits = YES;
  if (!edits)
    XCTFail(@"%@", @"a sample opens where reports are edited");
  // Otherwise the document outlives the test and the next one finds it in front.
  [doc close];
}




// MS-RDL requires Query/DataSourceName, so a dataset needs a source first.
- (void)testADatasetNeedsADataSourceToReadFrom {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:
                                                          [RDLReport emptyReportNamed:@"Empty"]];
  RDLDatasetNavigator *nav = [[RDLDatasetNavigator alloc] initWithFrame:NSMakeRect(0, 0, 260, 300)
                                                                context:ctx];
  if ([nav canAddDataSet])
    XCTFail(@"%@", @"a report with no data source cannot have a dataset yet");

  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Files";
  source.dataProvider = @"JSON";
  source.connectString = @"jsondata=[]";
  [ctx.report.dataSources addObject:source];
  if (![nav canAddDataSet]) {
    XCTFail(@"%@", @"with a source in the report, a dataset can be added");
    return;
  }
  [nav addDataSet:nil];
  RDLDataSet *added = [ctx.report.dataSets firstObject];
  if (added == nil) {
    XCTFail(@"%@", @"adding should make a dataset");
    return;
  }
  if (![added.dataSourceName isEqualToString:@"Files"])
    XCTFail(@"%@", [NSString stringWithFormat:@"reads from %@", added.dataSourceName]);
  if (![added.commandText isEqualToString:@"$[*]"])
    XCTFail(@"%@", [NSString stringWithFormat:@"query is %@", added.commandText]);
}








// Read off the pixels: a band as faint as the paper is not drawn.
- (void)testTheTablixHandleBandIsActuallyVisible {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  // An unselected tablix draws only its cells.
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  NSSize size = [RDLPageGeometry canvasSizeForReport:report zoom:1.0];
  // Through the canvas view itself: a hand-made bitmap context crashed GNUstep's gstate stack.
  RDLCanvasView *view =
      [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height) context:ctx];
  RDLPageGeometry *geometry = [view geometry];
  NSRect rect = NSZeroRect;
  if (![geometry findRectOfItem:tablix rect:&rect]) {
    XCTFail(@"%@", @"the tablix should have a rect");
    return;
  }
  NSBitmapImageRep *bitmap = RDLRenderViewRegion(view, [view bounds]);

  // The canvas paints paper #f6f1e8.
  NSColor *paper = [[NSColor colorWithCalibratedRed:0.965 green:0.945 blue:0.910 alpha:1]
      colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  NSColor *band = [[bitmap colorAtX:(NSInteger)(NSMinX(rect) + 20)
                                  y:(NSInteger)(NSMinY(rect) - 6)]
      colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  NSColor *left = [[bitmap colorAtX:(NSInteger)(NSMinX(rect) - 6)
                                  y:(NSInteger)(NSMidY(rect))]
      colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  if (band == nil || left == nil) {
    XCTFail(@"%@", @"nothing was drawn where the band belongs");
    return;
  }
  for (NSColor *sample in @[ band, left ]) {
    CGFloat difference = fabs([sample redComponent] - [paper redComponent]) +
                         fabs([sample greenComponent] - [paper greenComponent]) +
                         fabs([sample blueComponent] - [paper blueComponent]);
    if (difference < 0.15)
      XCTFail(@"%@", [NSString stringWithFormat:@"the band is invisible against the page: %@",
                                                sample]);
  }

  CGFloat boundary = NSMinX(rect) + [RDLTablixGeometry widthOfBodyColumn:0 of:tablix];
  NSColor *seam = [[bitmap colorAtX:(NSInteger)boundary y:(NSInteger)(NSMinY(rect) - 6)]
      colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  CGFloat fromFill = fabs([seam redComponent] - [band redComponent]) +
                     fabs([seam greenComponent] - [band greenComponent]) +
                     fabs([seam blueComponent] - [band blueComponent]);
  if (fromFill < 0.1)
    XCTFail(@"%@", [NSString stringWithFormat:@"the handles are not separated from each other: "
                                              @"%@ at the seam, %@ in the middle", seam, band]);
}

// Until selected, a tablix draws no handle band over the items beside it.
- (void)testATablixIsSelectedWholeBeforeItsCellsAre {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  NSRect rect = NSZeroRect;
  if (![[canvas geometry] findRectOfItem:tablix rect:&rect]) {
    XCTFail(@"%@", @"the canvas has no rect for the tablix");
    return;
  }
  if ([ctx engagedTablix] != nil)
    XCTFail(@"%@", @"nothing is selected to begin with");

  NSPoint inCell = NSMakePoint(NSMidX(rect), NSMinY(rect) + 4);
  [canvas mouseDown:RDLMouseEventInView(canvas, inCell, NSEventTypeLeftMouseDown, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, inCell, NSEventTypeLeftMouseUp, 1)];
  if (ctx.selection.item != tablix)
    XCTFail(@"%@", [NSString stringWithFormat:@"the first click selects the region, not %@",
                                              ctx.selection.item]);
  if ([ctx engagedTablix] != tablix)
    XCTFail(@"%@", @"and that makes it the region being worked in");

  [canvas mouseDown:RDLMouseEventInView(canvas, inCell, NSEventTypeLeftMouseDown, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, inCell, NSEventTypeLeftMouseUp, 1)];
  if (ctx.selection.item == nil || ctx.selection.item == tablix)
    XCTFail(@"%@", @"the second click picks out the cell's contents");
  if ([ctx engagedTablix] != tablix)
    XCTFail(@"%@", @"which is still inside the same region");
}

// An unclosed group made the next undo throw "too many nested undo groups".
- (void)testDraggingAColumnLeavesTheUndoStackBalanced {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  NSString *first = RDLHeadingsOf(tablix)[0];
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:tablix rect:&rect];
  CGFloat x = NSMinX(rect);
  for (NSUInteger i = 0; i < 2; i++)
    x += [RDLTablixGeometry widthOfBodyColumn:i of:tablix];

  [canvas mouseDown:RDLMouseEventInView(canvas, NSMakePoint(NSMinX(rect) + 6, NSMinY(rect) - 6),
                                        NSEventTypeLeftMouseDown, 1)];
  [canvas mouseDragged:RDLMouseEventInView(canvas, NSMakePoint(x + 6, NSMinY(rect) - 6),
                                           NSEventTypeLeftMouseDragged, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, NSMakePoint(x + 6, NSMinY(rect) - 6),
                                      NSEventTypeLeftMouseUp, 1)];

  if ([ctx.document.undoManager groupingLevel] != 0) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the drag left %ld undo groups open",
                                              (long)[ctx.document.undoManager groupingLevel]]);
    return;
  }
  [ctx.document.undoManager undo];
  if (![RDLHeadingsOf(tablix)[0] isEqualToString:first])
    XCTFail(@"%@", @"undo should put the column back where it was");
}



- (void)testGroupsAreReNestedByDraggingInThePane {
  RDLReport *report = [RDLSamples regionalSales];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *matrix = RDLFirstTablixOf(report);
  [ctx.selection selectItem:matrix inBandWithKey:@"body"];
  RDLGroupsView *pane = [[RDLGroupsView alloc] initWithFrame:NSMakeRect(0, 0, 700, 140) context:ctx];
  NSOutlineView *outline = [pane valueForKey:@"outline"];

  id axisNode = [outline itemAtRow:0];
  RDLTablixMember *outer = [outline itemAtRow:1];
  RDLTablixMember *inner = [outline itemAtRow:2];
  if (![outer isKindOfClass:[RDLTablixMember class]] || ![inner isKindOfClass:[RDLTablixMember class]]) {
    XCTFail(@"%@", @"the crosstab nests two row groups, which is what re-nesting needs");
    return;
  }
  NSString *outerName = outer.groupName, *innerName = inner.groupName;

  NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
  if (![pane outlineView:outline writeItems:@[ inner ] toPasteboard:pb])
    XCTFail(@"%@", @"a group should be draggable");
  if ([pane outlineView:outline validateDrop:nil proposedItem:axisNode proposedChildIndex:0] ==
      NSDragOperationNone)
    XCTFail(@"%@", @"dropping a row group above the outermost one should be allowed");
  if (![pane outlineView:outline acceptDrop:nil item:axisNode childIndex:0])
    XCTFail(@"%@", @"the drop should have re-nested the groups");
  if (![[(RDLTablixMember *)[outline itemAtRow:1] groupName] isEqualToString:innerName])
    XCTFail(@"the inner group should now be outermost, the pane lists %@",
            [(RDLTablixMember *)[outline itemAtRow:1] groupName]);
  RDLTablixMember *nowOuter = [outline itemAtRow:1];
  if (![[(RDLTextbox *)nowOuter.header.item value].source
          isEqualToString:[[nowOuter.groupExpressions firstObject] source]])
    XCTFail(@"%@", @"a group's header should go with it");

  [[ctx.document undoManager] undo];
  if (![[(RDLTablixMember *)[outline itemAtRow:1] groupName] isEqualToString:outerName])
    XCTFail(@"%@", @"undo should put the nesting back");

  id columns = nil;  // the Column Groups heading, whatever row it is on
  for (NSInteger row = 0; row < [outline numberOfRows]; row++)
    if (![[outline itemAtRow:row] isKindOfClass:[RDLTablixMember class]] && row > 0)
      columns = [outline itemAtRow:row];
  [pane outlineView:outline writeItems:@[ [outline itemAtRow:1] ] toPasteboard:pb];
  if (columns != nil &&
      [pane outlineView:outline validateDrop:nil proposedItem:columns proposedChildIndex:0] !=
          NSDragOperationNone)
    XCTFail(@"%@", @"a row group should not be dropped among the column groups");
}

// Report Builder draws a group as a bracket and a movable column as a grip, and refuses the drag.
- (void)testAGroupsHandleCannotBeDraggedAndSaysSo {
  RDLReport *report = [RDLSamples regionalSales];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *matrix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      matrix = (RDLTablix *)item;
  if ([RDLTablixGeometry headerColumnCountOf:matrix] == 0) {
    XCTFail(@"%@", @"the crosstab groups its rows, which is the point of it");
    return;
  }
  if ([RDLTablixGeometry tablix:matrix columnIsMovable:0])
    XCTFail(@"%@", @"a group's header column is not a column you can reorder");
  NSUInteger onlyBody = [RDLTablixGeometry headerColumnCountOf:matrix];
  if ([RDLTablixGeometry tablix:matrix columnIsMovable:onlyBody])
    XCTFail(@"%@", @"a table with one column has nothing to move it past");

  RDLReport *invoice = [RDLSamples atelierInvoice];
  RDLTablix *table = nil;
  for (RDLItem *item in invoice.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      table = (RDLTablix *)item;
  if (![RDLTablixGeometry tablix:table columnIsMovable:0])
    XCTFail(@"%@", @"a table with several columns can have them reordered");

  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  [ctx.selection selectItem:matrix inBandWithKey:@"body"];
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:matrix rect:&rect];
  NSString *before = [RDLEditor XMLStringForItem:matrix];
  CGFloat x = NSMinX(rect);
  for (NSUInteger i = 0; i < 2; i++)
    x += [RDLTablixGeometry widthOfBodyColumn:i of:matrix];
  [canvas mouseDown:RDLMouseEventInView(canvas, NSMakePoint(NSMinX(rect) + 6, NSMinY(rect) - 6),
                                        NSEventTypeLeftMouseDown, 1)];
  [canvas mouseDragged:RDLMouseEventInView(canvas, NSMakePoint(x + 6, NSMinY(rect) - 6),
                                           NSEventTypeLeftMouseDragged, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, NSMakePoint(x + 6, NSMinY(rect) - 6),
                                      NSEventTypeLeftMouseUp, 1)];
  if (![[RDLEditor XMLStringForItem:matrix] isEqualToString:before])
    XCTFail(@"%@", @"dragging a group handle must not rearrange anything");
  if ([ctx.document.undoManager groupingLevel] != 0)
    XCTFail(@"%@", @"and it must not leave an undo group open");
  if (ctx.selection.item != matrix)
    XCTFail(@"%@", @"the press still selects the region, which is what a handle is for");
}

// End to end: correct geometry is not the same as a wired drag.
- (void)testDraggingAColumnHandleMovesTheColumn {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  NSString *first = RDLHeadingsOf(tablix)[0];
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];

  RDLPageGeometry *geometry = [canvas geometry];
  NSRect rect = NSZeroRect;
  if (![geometry findRectOfItem:tablix rect:&rect]) {
    XCTFail(@"%@", @"the canvas has no rect for the tablix");
    return;
  }
  NSPoint grab = NSMakePoint(NSMinX(rect) + 6, NSMinY(rect) - 4);
  CGFloat x = NSMinX(rect);
  for (NSUInteger i = 0; i < 2; i++)
    x += [RDLTablixGeometry widthOfBodyColumn:i of:tablix];
  NSPoint drop = NSMakePoint(x + 6, NSMinY(rect) - 4);

  [canvas mouseDown:RDLMouseEventInView(canvas, grab, NSEventTypeLeftMouseDown, 1)];
  [canvas mouseDragged:RDLMouseEventInView(canvas, drop, NSEventTypeLeftMouseDragged, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, drop, NSEventTypeLeftMouseUp, 1)];

  if ([RDLHeadingsOf(tablix)[0] isEqualToString:first]) {
    XCTFail(@"dragging the handle did not move the column: %@", RDLHeadingsOf(tablix));
    return;
  }
  if (![RDLHeadingsOf(tablix)[2] isEqualToString:first])
    XCTFail(@"it landed in the wrong place: %@", RDLHeadingsOf(tablix));
}

// The canvas draws the header columns the layout engine prints, or the grid sits left of where it prints.
- (void)testAGroupedTablixDrawsItsRowHeaderColumn {
  RDLReport *report = [RDLSamples workshopByFinish];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  NSArray<NSString *> *groups = [RDLTablixGeometry groupBracketLabelsOf:tablix axis:RDLTablixAxisRows];
  if ([groups count] == 0) {
    XCTFail(@"%@", @"the sample groups its rows, which is the point of it");
    return;
  }
  NSUInteger headers = [RDLTablixGeometry headerColumnCountOf:tablix];
  if (headers != [groups count]) {
    XCTFail(@"%@", [NSString stringWithFormat:@"%lu header columns for %lu groups",
                                              (unsigned long)headers,
                                              (unsigned long)[groups count]]);
    return;
  }
  if ([RDLTablixGeometry columnCountOf:tablix] !=
      headers + [tablix.tablixBody.columns count])
    XCTFail(@"%@", @"the grid counts both");
  if ([RDLTablixGeometry itemOf:tablix inRow:1 column:0] == nil)
    XCTFail(@"%@", @"the group's header belongs in its header column");
  if ([RDLTablixGeometry cellOf:tablix inRow:1 column:0] != nil)
    XCTFail(@"%@", @"a header column is not a body cell");
  if ([RDLTablixGeometry cellOf:tablix inRow:1 column:headers] !=
      [tablix.tablixBody.rows[1].cells firstObject])
    XCTFail(@"%@", @"the first body cell sits after the header columns");
}

- (void)testAColumnCanBeDraggedToAnotherPlace {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  NSArray<NSString *> *before = RDLHeadingsOf(tablix);
  if ([before count] < 3) {
    XCTFail(@"%@", @"the invoice has several columns");
    return;
  }
  NSString *movedHeader = before[0];

  RDLPageGeometry *geometry = [RDLPageGeometry geometryForReport:report
paperOrigin:NSMakePoint(0, 0)];
  NSRect rect = NSZeroRect;
  [geometry findRectOfItem:tablix rect:&rect];
  NSUInteger column = 99;
  if (![RDLTablixGeometry tablix:tablix
                        itemRect:rect
             handleColumnAtPoint:NSMakePoint(NSMinX(rect) + 4, NSMinY(rect) - 4)
                          column:&column] ||
      column != 0) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the first column's handle is above it: %lu",
                                              (unsigned long)column]);
    return;
  }
  NSUInteger ignored = 0;
  if ([RDLTablixGeometry tablix:tablix
                       itemRect:rect
            handleColumnAtPoint:NSMakePoint(NSMinX(rect) - 4, NSMinY(rect) - 4)
                         column:&ignored])
    XCTFail(@"%@", @"the corner moves the region, not a column");

  CGFloat x = NSMinX(rect);
  for (NSUInteger i = 0; i < 2; i++)
    x += [RDLTablixGeometry widthOfBodyColumn:i of:tablix];
  NSUInteger target = 0;
  if (![RDLTablixGeometry tablix:tablix
                        itemRect:rect
               dropColumnAtPoint:NSMakePoint(x + 4, NSMinY(rect) - 4)
                          column:&target]) {
    XCTFail(@"%@", @"the drop should land in a column");
    return;
  }
  [ctx.editor moveTablixColumnAtIndex:0
                              toIndex:(NSUInteger)[RDLTablixGeometry bodyColumnOf:tablix
                                                                    forGridColumn:target]
                             ofTablix:tablix];
  if (![RDLHeadingsOf(tablix)[2] isEqualToString:movedHeader])
    XCTFail(@"the column should have moved: %@", RDLHeadingsOf(tablix));
  [ctx.document.undoManager undo];
  if (![RDLHeadingsOf(tablix)[0] isEqualToString:movedHeader])
    XCTFail(@"%@", @"and one undo should put it back");
}

- (void)testTheTablixHandleBandSelectsTheWholeRegion {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  RDLPageGeometry *geometry = [RDLPageGeometry geometryForReport:report
paperOrigin:NSMakePoint(0, 0)];
  NSRect rect = NSZeroRect;
  if (![geometry findRectOfItem:tablix rect:&rect]) {
    XCTFail(@"%@", @"the tablix should have a rect");
    return;
  }
  NSString *kind = nil, *bandKey = nil;
  NSRect hitRect = NSZeroRect;

  // No band is drawn outside the rect, so nothing invisible covers a neighbouring item.
  RDLItem *first = [geometry itemAtPoint:NSMakePoint(NSMidX(rect), NSMinY(rect) + 4)
                                    kind:&kind
                                 bandKey:&bandKey
                                    rect:&hitRect];
  if (first != tablix)
    XCTFail(@"%@", [NSString stringWithFormat:@"a click on an unselected tablix should select "
                                              @"the region, not %@", first]);
  if ([geometry itemAtPoint:NSMakePoint(NSMidX(rect), NSMinY(rect) - 4)
                       kind:&kind
                    bandKey:&bandKey
                       rect:&hitRect] != nil)
    XCTFail(@"%@", @"an unselected tablix has no handle band, so it catches nothing outside it");

  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  geometry.engagedTablix = [ctx engagedTablix];

  RDLItem *inside = [geometry itemAtPoint:NSMakePoint(NSMidX(rect), NSMinY(rect) + 4)
                                     kind:&kind
                                  bandKey:&bandKey
                                     rect:&hitRect];
  if (inside == tablix)
    XCTFail(@"%@", @"a click inside the grid lands in a cell");

  RDLItem *band = [geometry itemAtPoint:NSMakePoint(NSMidX(rect), NSMinY(rect) - 4)
                                   kind:&kind
                                bandKey:&bandKey
                                   rect:&hitRect];
  if (band != tablix) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the handle band should select the tablix: %@",
                                              band]);
    return;
  }
  if (![kind isEqualToString:RDLHandleMove])
    XCTFail(@"%@", @"and the region can be dragged by its band");
  if ([geometry itemAtPoint:NSMakePoint(NSMinX(rect) - 4, NSMidY(rect))
                       kind:&kind
                    bandKey:&bandKey
                       rect:&hitRect] != tablix)
    XCTFail(@"%@", @"the band down the left selects it too");
  (void)ctx;
}

// The band scales with the zoom, and hit-testing has to agree with the drawing.
- (void)testTheTablixHandleBandScalesWithTheZoom {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;

  RDLPageGeometry *geometry = [RDLPageGeometry geometryForReport:report
                                                    paperOrigin:NSMakePoint(0, 0)];
  NSRect rect = NSZeroRect;
  if (![geometry findRectOfItem:tablix rect:&rect]) {
    XCTFail(@"%@", @"the tablix should have a rect");
    return;
  }
  geometry.engagedTablix = tablix;
  NSRect band = RDLTablixHandleRect(rect);
  if (fabs((NSMinY(rect) - NSMinY(band)) - RDLTablixHandleBand) > 0.01)
    XCTFail(@"%@", @"the band is one thickness above the region in model space");
  NSSize drawn = [RDLCanvasViewTransform(2.0) transformSize:band.size];
  if (fabs(drawn.height - 2 * NSHeight(band)) > 0.01)
    XCTFail(@"%@", @"at 200% the band should be drawn twice as thick");

  // Converting back through the transform halves the distance while the band stays as thick.
  CGFloat outsideOnScreen = RDLTablixHandleBand + 6;
  for (NSNumber *z in @[ @1.0, @2.0 ]) {
    CGFloat zoom = [z doubleValue];
    NSPoint onScreen = NSMakePoint(NSMidX(rect) * zoom, NSMinY(rect) * zoom - outsideOnScreen);
    NSString *kind = nil, *bandKey = nil;
    RDLItem *at = [geometry itemAtPoint:RDLModelPointFromView(onScreen, zoom)
                                   kind:&kind
                                bandKey:&bandKey
                                   rect:NULL];
    if (zoom == 1.0 && at == tablix)
      XCTFail(@"%@", @"at 100% that point is above the band, not in it");
    if (zoom == 2.0 && at != tablix)
      XCTFail(@"%@", @"at 200% the band reaches that far and should be hit");
  }
}

// The bounds are the context's, so the popup and the keyboard cannot disagree.
- (void)testTheCanvasZoomsToFourHundredPercent {
  RDLEditingContext *ctx =
      [[RDLEditingContext alloc] initWithReport:[RDLSamples atelierInvoice]];
  ctx.zoom = 4.0;
  if (fabs(ctx.zoom - 4.0) > 0.001)
    XCTFail(@"%@", @"400% should be reachable");
  ctx.zoom = 9.0;
  if (fabs(ctx.zoom - RDLMaximumZoom) > 0.001)
    XCTFail(@"%@", @"and anything past the maximum clamps to it");
  ctx.zoom = 0.01;
  if (fabs(ctx.zoom - RDLMinimumZoom) > 0.001)
    XCTFail(@"%@", @"as does anything below the minimum");

  ctx.zoom = 1.0;
  NSUInteger presses = 0;
  while (ctx.zoom < RDLMaximumZoom && presses < 100) {
    [ctx zoomIn];
    presses++;
  }
  if (fabs(ctx.zoom - RDLMaximumZoom) > 0.001)
    XCTFail(@"%@", @"zoom in should reach the maximum");
  if (presses > 20)
    XCTFail(@"%@", [NSString stringWithFormat:@"%lu presses to zoom from 100%% to 400%%",
                                              (unsigned long)presses]);
  presses = 0;
  while (ctx.zoom > RDLMinimumZoom && presses < 100) {
    [ctx zoomOut];
    presses++;
  }
  if (fabs(ctx.zoom - RDLMinimumZoom) > 0.001)
    XCTFail(@"%@", @"zoom out should reach the minimum again");
}

- (void)testThePaneOffersOnlyWhatCanBeDoneToAGroup {
  RDLReport *report = [RDLSamples harborManifest];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  RDLGroupsView *pane = [[RDLGroupsView alloc] initWithFrame:NSMakeRect(0, 0, 700, 140) context:ctx];
  NSOutlineView *outline = [pane valueForKey:@"outline"];

  RDLTablixMember *details = [[pane allGroupsOnAxis:RDLTablixAxisRows] firstObject];
  if (details == nil || [details.groupExpressions count]) {
    XCTFail(@"%@", @"a plain table's one row group is its details");
    return;
  }
  id<NSOutlineViewDataSource> source = (id<NSOutlineViewDataSource>)pane;
  NSString *shown = [source outlineView:outline
              objectValueForTableColumn:[[outline tableColumns] firstObject]
                                 byItem:details];
  if (![shown isEqualToString:@"(Details)"])
    XCTFail(@"the details group should read as what it is, it reads %@", shown);

  [pane selectGroup:details axis:RDLTablixAxisRows];
  NSMenu *menu = [outline menu];
  [(id<NSMenuDelegate>)pane menuNeedsUpdate:menu];
  NSMenu *places = [[menu itemWithTitle:@"Add Group"] submenu];
  if ([places indexOfItemWithTitle:@"Child Group"] >= 0)
    XCTFail(@"%@", @"nothing goes inside a details group, so it should not be offered");
  if ([places indexOfItemWithTitle:@"Parent Group"] < 0)
    XCTFail(@"%@", @"a group can still go round the details, which is how a table is grouped");
  if ([menu itemWithTitle:@"Add Total"] != nil)
    XCTFail(@"%@", @"a details group has nothing to total");
  if ([menu itemWithTitle:@"Delete Group"] == nil)
    XCTFail(@"%@", @"the details group can go, as Report Builder allows");

  [pane addTotalFromMenu:[[NSMenuItem alloc] initWithTitle:@"After" action:NULL keyEquivalent:@""]];
  if ([pane.heading rangeOfString:@"nothing to total"].location == NSNotFound)
    XCTFail(@"the pane should say why a details group has no total, it says %@", pane.heading);
  NSUInteger was = [[pane allGroupsOnAxis:RDLTablixAxisRows] count];
  if ([pane addGroupWithExpression:@"=Fields!Port.Value" placement:RDLGroupPlacementChild] != nil)
    XCTFail(@"%@", @"nothing goes inside a details group");
  if ([pane.heading rangeOfString:@"groups on nothing"].location == NSNotFound)
    XCTFail(@"the pane should say why nothing went inside it, it says %@", pane.heading);
  if ([[pane allGroupsOnAxis:RDLTablixAxisRows] count] != was)
    XCTFail(@"%@", @"and nothing should have happened to the table");

  [pane selectAxis:RDLTablixAxisRows];
  RDLTablixMember *region = [pane addGroupWithExpression:@"=Fields!Port.Value"
                                               placement:RDLGroupPlacementChild];
  if (region == nil) {
    XCTFail(@"%@", @"a group should still go round the details");
    return;
  }
  [pane selectGroup:region axis:RDLTablixAxisRows];
  [(id<NSMenuDelegate>)pane menuNeedsUpdate:menu];
  for (NSString *wanted in @[ @"Add Total", @"Delete Group" ])
    if ([menu itemWithTitle:wanted] == nil)
      XCTFail(@"a group that groups on something should offer %@", wanted);
  if ([[[menu itemWithTitle:@"Add Group"] submenu] indexOfItemWithTitle:@"Child Group"] < 0)
    XCTFail(@"%@", @"and a group inside it");
  NSUInteger rows = [tablix.tablixBody.rows count];
  [pane addTotalFromMenu:[[[menu itemWithTitle:@"Add Total"] submenu] itemWithTitle:@"After"]];
  if ([tablix.tablixBody.rows count] <= rows)
    XCTFail(@"%@", @"a total beside a real group should add a row");
}

- (void)testTheGroupsPaneCollapsesAndComesBack {
  RDLReport *report = [RDLSamples harborManifest];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSSplitView *split = [wc valueForKey:@"centerSplit"];
  NSView *host = [wc valueForKey:@"groupsHost"];
  if (![split isKindOfClass:[NSSplitView class]] || ![host isDescendantOf:split]) {
    XCTFail(@"%@", @"the canvas and the groups pane should share a split view");
    return;
  }
  if (![wc groupsPaneIsShowing])
    XCTFail(@"%@", @"the groups pane should be showing to begin with");
  if (![(id<NSSplitViewDelegate>)wc splitView:split canCollapseSubview:host] ||
      [(id<NSSplitViewDelegate>)wc splitView:split
                          canCollapseSubview:[wc valueForKey:@"canvasArea"]])
    XCTFail(@"%@", @"the groups pane should collapse and the canvas should not");

  // A known window: the default size differs by machine. On-screen so GNUstep sizes the centre split.
  [[wc window] orderFront:nil];
  [[wc window] setFrame:NSMakeRect(60, 60, 1100, 900) display:YES];

  CGFloat was = NSHeight([host frame]);
  [wc toggleGroupsPane:nil];
  // A collapsed subview keeps its frame, so the split view says whether it is shut.
  if ([wc groupsPaneIsShowing] || ![split isSubviewCollapsed:host])
    XCTFail(@"%@", @"the pane should be shut");
  if (NSHeight([[wc valueForKey:@"canvasArea"] frame]) < NSHeight([split bounds]) - 20)
    XCTFail(@"%@", @"the canvas should take the room the pane gave up");

  [wc toggleGroupsPane:nil];
  if (![wc groupsPaneIsShowing] || fabs(NSHeight([host frame]) - was) > 1)
    XCTFail(@"the pane should come back the height it was (%g), it is %g", was,
            NSHeight([host frame]));

  // The centre split once answered the side panes' rule, measured across the window.
  [[wc window] setFrame:NSMakeRect(60, 60, 620, 900) display:YES];
  [wc toggleGroupsPane:nil];
  [wc toggleGroupsPane:nil];
  if (fabs(NSHeight([host frame]) - was) > 1)
    XCTFail(@"in a narrow window it should still be %g, it is %g", was, NSHeight([host frame]));
  [[wc window] setFrame:NSMakeRect(60, 60, 1100, 900) display:YES];

  // Chrome differs by platform, so judge against the room actually left at the minimum size.
  [[wc window] setFrame:NSMakeRect(60, 60, 1100, 400) display:YES];
  [wc toggleGroupsPane:nil];  // shut
  [wc toggleGroupsPane:nil];  // and open again, into whatever room there is
  CGFloat squeezed = NSHeight([host frame]);
  CGFloat canvas = NSHeight([[wc valueForKey:@"canvasArea"] frame]);
  // 200 is the canvas's floor (kRDLCanvasMinimumHeight).
  CGFloat room = NSHeight([split bounds]) - 200 - [split dividerThickness];
  if (room < was - 1) {
    if (squeezed >= was || squeezed > room + 1)
      XCTFail(@"a short window should squeeze the pane to its room (%g), it gave %g", room, squeezed);
  } else if (fabs(squeezed - was) > 1) {
    XCTFail(@"with room for it the pane should keep %g, it gave %g", was, squeezed);
  }
  if (canvas < 199)
    XCTFail(@"the canvas should keep its floor, it has %g", canvas);
  [wc toggleGroupsPane:nil];
  [[wc window] setFrame:NSMakeRect(60, 60, 1100, 900) display:YES];
  [wc toggleGroupsPane:nil];
  if (fabs(NSHeight([host frame]) - was) > 1)
    XCTFail(@"with room again it should be %g, it is %g", was, NSHeight([host frame]));

  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Row and Column Groups"
                                                action:@selector(toggleGroupsPane:)
                                         keyEquivalent:@""];
  [wc validateMenuItem:item];
  if ([item state] != NSOnState)
    XCTFail(@"%@", @"the menu item should be ticked while the pane is showing");
  [wc toggleGroupsPane:nil];
  [wc validateMenuItem:item];
  if ([item state] != NSOffState)
    XCTFail(@"%@", @"and unticked once it is shut");
}

// The buttons once took clicks and did nothing.
- (void)testTheGroupsPanesButtonsSayWhatTheyCanDo {
  RDLReport *report = [RDLSamples harborManifest];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  RDLGroupsView *pane = [[RDLGroupsView alloc] initWithFrame:NSMakeRect(0, 0, 700, 140) context:ctx];
  NSButton *inside = [pane valueForKey:@"addGroupButton"];
  NSButton *beside = [pane valueForKey:@"addAdjacentButton"];
  NSButton *remove = [pane valueForKey:@"deleteGroupButton"];
  NSButton *properties = [pane valueForKey:@"editGroupButton"];
  if (inside == nil || beside == nil || remove == nil || properties == nil) {
    XCTFail(@"%@", @"the pane's four buttons should be wired up");
    return;
  }
  [pane selectAxis:RDLTablixAxisRows];
  if (![inside isEnabled] || [remove isEnabled] || [properties isEnabled])
    XCTFail(@"%@", @"with a heading picked out only grouping is on offer");

  RDLTablixMember *added = [pane addGroupWithExpression:@"=Fields!Port.Value"
                                              placement:RDLGroupPlacementChild];
  if (added == nil) {
    XCTFail(@"%@", @"the group should have been added");
    return;
  }
  if (![inside isEnabled] || ![beside isEnabled] || ![remove isEnabled] || ![properties isEnabled])
    XCTFail(@"%@", @"a group picked out can be grouped round, deleted and opened");
  NSUInteger was = [[pane allGroupsOnAxis:RDLTablixAxisRows] count];
  [pane deleteGroup:nil];
  if ([[pane allGroupsOnAxis:RDLTablixAxisRows] count] != was - 1)
    XCTFail(@"%@", @"Delete should delete the group it offered to delete");

  RDLTablixMember *details = nil;
  for (RDLTablixMember *m in [pane allGroupsOnAxis:RDLTablixAxisRows])
    if ([m.groupExpressions count] == 0)
      details = m;
  if (details == nil || ![pane selectGroup:details axis:RDLTablixAxisRows]) {
    XCTFail(@"%@", @"the pane should list the details group, as Report Builder does");
    return;
  }
  if ([inside isEnabled])
    XCTFail(@"%@", @"the details group groups on nothing, so nothing goes inside it");
  if (![properties isEnabled] || ![beside isEnabled])
    XCTFail(@"%@", @"a group may still go beside it, and its properties be looked at");
}

- (void)testTheGroupsPaneEditsBothAxes {
  RDLReport *report = [RDLSamples harborManifest];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  RDLGroupsView *pane = [[RDLGroupsView alloc] initWithFrame:NSMakeRect(0, 0, 700, 140) context:ctx];

  NSUInteger before = [[pane allGroupsOnAxis:RDLTablixAxisRows] count];
  [pane selectAxis:RDLTablixAxisRows];
  RDLTablixMember *added = [pane addGroupWithExpression:@"=Fields!Port.Value"
                                              placement:RDLGroupPlacementChild];
  if (added == nil || [[pane allGroupsOnAxis:RDLTablixAxisRows] count] != before + 1) {
    XCTFail(@"%@", @"grouping the rows should add a group, and pick it out");
    return;
  }
  if (pane.selectedGroup != added)
    XCTFail(@"%@", @"the group just added should be the one picked out");
  if (![[added.groupExpressions.firstObject source] isEqualToString:@"=Fields!Port.Value"])
    XCTFail(@"it should group on the field asked for, not on %@",
            [added.groupExpressions.firstObject source]);

  [pane deleteGroup:nil];
  if ([[pane allGroupsOnAxis:RDLTablixAxisRows] count] != before || [[tablix structuralProblems] count])
    XCTFail(@"deleting should take it away and leave the table sound: %@",
            [tablix structuralProblems]);

  NSUInteger columns = [[pane allGroupsOnAxis:RDLTablixAxisColumns] count];
  [pane selectAxis:RDLTablixAxisColumns];
  if ([pane addGroupWithExpression:@"=Fields!Port.Value" placement:RDLGroupPlacementChild] == nil ||
      [[pane allGroupsOnAxis:RDLTablixAxisColumns] count] != columns + 1)
    XCTFail(@"%@", @"grouping the columns should add a column group");
  [pane deleteGroup:nil];
  if ([[pane allGroupsOnAxis:RDLTablixAxisColumns] count] != columns)
    XCTFail(@"%@", @"and deleting should take it away again");
}

- (void)testSelectingAnythingBringsTheAttributesForward {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSTabView *right = [wc valueForKey:@"rightTabView"];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;

  [right selectTabViewItemAtIndex:0];
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  if ([right indexOfTabViewItem:[right selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"selecting an element should show its attributes");
  RDLInspectorView *inspector = [wc valueForKey:@"inspector"];
  if ([[inspector valueForKey:@"tablixBox"] isHidden])
    XCTFail(@"%@", @"and the attributes shown should be the tablix's");

  [right selectTabViewItemAtIndex:0];
  [ctx.selection selectCellOfTablix:tablix row:1 column:0 inBandWithKey:@"body"];
  if ([right indexOfTabViewItem:[right selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"selecting a cell should show its attributes too");

  [right selectTabViewItemAtIndex:0];
  [ctx.selection selectReport];
  if ([right indexOfTabViewItem:[right selectedTabViewItem]] != 0)
    XCTFail(@"%@", @"selecting the report should leave the Report tab showing");
}

// The panel's height once followed a formula that put buttons under the caption.
- (void)testTheInsertPanelIsTallEnoughForEveryKind {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  if (![wc loadAddElementPanel]) {
    XCTFail(@"%@", @"the Add Element panel did not load");
    return;
  }
  [ctx.selection selectBandWithKey:@"body"];
  NSArray<NSNumber *> *kinds = [ctx allowedElementKinds];
  [wc layOutAddElementPanelForKinds:kinds];

  NSWindow *panel = [wc valueForKey:@"palettePanel"];
  NSView *content = [panel contentView];
  NSTextField *caption = [wc valueForKey:@"paletteInfoLabel"];
  NSButton *cancel = [wc valueForKey:@"paletteCancelButton"];
  NSMutableArray<NSValue *> *rows = [NSMutableArray array];
  // Each kind's button is a copy of the XIB's hidden prototype.
  for (NSView *view in [content subviews]) {
    if (view == caption || view == cancel || [view isHidden])
      continue;
    [rows addObject:[NSValue valueWithRect:[view frame]]];
    if (![view isKindOfClass:[NSButton class]] || [(NSButton *)view target] != [cancel target] || [cancel target] == nil ||
        !sel_isEqual([(NSButton *)view action], @selector(paletteChoose:)))
      XCTFail(@"%@", @"a kind's button should choose it in the designer");
  }
  if ([rows count] != [kinds count]) {
    XCTFail(@"%@", [NSString stringWithFormat:@"%lu buttons for %lu kinds",
                                              (unsigned long)[rows count],
                                              (unsigned long)[kinds count]]);
    return;
  }
  for (NSValue *value in rows) {
    NSRect r = [value rectValue];
    if (!NSContainsRect([content bounds], r))
      XCTFail(@"%@", [NSString stringWithFormat:@"a button at %@ is outside the panel %@",
                                                NSStringFromRect(r),
                                                NSStringFromRect([content bounds])]);
    if (NSIntersectsRect(r, [caption frame]))
      XCTFail(@"%@", @"a button is under the caption");
    if (NSIntersectsRect(r, [cancel frame]))
      XCTFail(@"%@", @"a button is under Cancel");
  }
}

- (void)testTheOutlineShowsATablixsRowsAndCells {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSOutlineView *outline = [wc valueForKey:@"outline"];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  RDLItem *cellItem = [tablix.tablixBody.rows[1].cells firstObject].item;

  NSMutableArray<NSString *> *titles = [NSMutableArray array];
  for (NSInteger row = 0; row < [outline numberOfRows]; row++)
    [titles addObject:[[outline dataSource] outlineView:outline
                              objectValueForTableColumn:[[outline tableColumns] firstObject]
                                                 byItem:[outline itemAtRow:row]] ?: @""];
  BOOL sawRow = NO, sawCell = NO;
  for (NSString *title in titles) {
    if ([title hasPrefix:@"Row "])
      sawRow = YES;
    if ([title hasPrefix:@"Column "] &&
        [title rangeOfString:cellItem.name ?: @"?"].location != NSNotFound)
      sawCell = YES;
  }
  if (!sawRow || !sawCell)
    XCTFail(@"%@", [NSString stringWithFormat:@"the outline should show the grid: %@", titles]);

  [ctx.selection selectItem:cellItem inBandWithKey:@"body"];
  NSInteger selected = [outline selectedRow];
  if (selected < 0) {
    XCTFail(@"%@", @"selecting a cell's item should highlight it in the outline");
    return;
  }
  NSString *title = [[outline dataSource] outlineView:outline
                            objectValueForTableColumn:[[outline tableColumns] firstObject]
                                               byItem:[outline itemAtRow:selected]];
  if ([title rangeOfString:cellItem.name ?: @"?"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"the highlighted row is %@", title]);
}

#pragma mark - A tablix is a container

// MS-RDL's CellContents holds 0 or 1, so a second item wraps both in a Rectangle, as Report Builder does.
- (void)testASecondItemInACellWrapsWhatIsThereInARectangle {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  if (tablix == nil || [tablix.tablixBody.rows count] < 2) {
    XCTFail(@"%@", @"the invoice sample has a table with a details row");
    return;
  }
  RDLTablixCell *cell = [tablix.tablixBody.rows[1].cells firstObject];
  RDLItem *was = cell.item;
  if (![was isKindOfClass:[RDLTextbox class]]) {
    XCTFail(@"%@", @"the details cell starts as a text box");
    return;
  }

  [ctx.selection selectItem:was inBandWithKey:@"body"];
  [ctx addItemOfKind:RDLItemKindSubreport];
  if (![cell.item isKindOfClass:[RDLRectangle class]]) {
    XCTFail(@"%@", [NSString stringWithFormat:@"the cell should now hold a Rectangle: %@",
                                              cell.item]);
    return;
  }
  RDLRectangle *box = (RDLRectangle *)cell.item;
  if ([box.items count] != 2 || box.items[0] != was ||
      ![box.items[1] isKindOfClass:[RDLSubreport class]])
    XCTFail(@"%@", [NSString stringWithFormat:@"with both things in it: %@", box.items]);
  [ctx.document.undoManager undo];
  if (cell.item != was)
    XCTFail(@"%@", @"undo should put the cell back as it was");
}

- (void)testEmptyingACellLeavesTheCellSelected {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  RDLTablixCell *cell = [tablix.tablixBody.rows[1].cells firstObject];
  [ctx.selection selectItem:cell.item inBandWithKey:@"body"];
  [ctx deleteSelectedItem];
  if (cell.item != nil) {
    XCTFail(@"%@", @"deleting a cell's contents should empty the cell");
    return;
  }
  if (ctx.selection.scope != RDLSelectionScopeTablixCell || ctx.selection.tablix != tablix ||
      ctx.selection.cellRow != 1 || ctx.selection.cellColumn != 0)
    XCTFail(@"%@", @"and the empty cell is what stays selected");

  [ctx addItemOfKind:RDLItemKindTextbox];
  if (![cell.item isKindOfClass:[RDLTextbox class]])
    XCTFail(@"%@", [NSString stringWithFormat:@"an empty cell takes what it is given: %@",
                                              cell.item]);
}

- (void)testTheCanvasFindsItemsInsideCells {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLTablix *tablix = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      tablix = (RDLTablix *)item;
  RDLItem *cellItem = [tablix.tablixBody.rows[1].cells firstObject].item;
  RDLPageGeometry *geometry = [RDLPageGeometry geometryForReport:report
paperOrigin:NSMakePoint(0, 0)];
  NSRect cellRect = NSZeroRect;
  if (![geometry findRectOfItem:cellItem rect:&cellRect]) {
    XCTFail(@"%@", @"an item in a cell has a rect of its own -- the cell's");
    return;
  }
  NSString *kind = nil;
  NSString *bandKey = nil;
  NSRect hitRect = NSZeroRect;
  // Until the region is selected the whole tablix is one object.
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  geometry.engagedTablix = [ctx engagedTablix];
  RDLItem *hit = [geometry itemAtPoint:NSMakePoint(NSMidX(cellRect), NSMidY(cellRect))
                                  kind:&kind
                               bandKey:&bandKey
                                  rect:&hitRect];
  if (hit != cellItem)
    XCTFail(@"%@", [NSString stringWithFormat:@"clicking a cell should hit what is in it: %@",
                                              hit]);
  if (![kind isEqualToString:RDLHandleCell])
    XCTFail(@"%@", [NSString stringWithFormat:@"a cell's item is not draggable: %@", kind]);
}

#pragma mark - Subreports

- (void)testASubreportCanBeAddedAndTheInspectorShowsIt {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:
                                                          [RDLReport emptyReportNamed:@"Master"]];
  [ctx.selection selectReport];
  [ctx addItemOfKind:RDLItemKindSubreport];
  RDLItem *added = [ctx selectedItem];
  if (![added isKindOfClass:[RDLSubreport class]]) {
    XCTFail(@"%@", @"a Subreport should be one of the elements that can be added");
    return;
  }
  if (![added.name isEqualToString:@"Subreport1"])
    XCTFail(@"%@", [NSString stringWithFormat:@"named %@", added.name]);

  RDLSubreport *sub = (RDLSubreport *)added;
  sub.reportName = @"Crates";
  RDLInspectorView *inspector = [[RDLInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 260, 600)
                                                                context:ctx];
  [inspector reload];
  NSTextField *nameField = [inspector valueForKey:@"subreportNameField"];
  NSView *box = [inspector valueForKey:@"subreportBox"];
  if (nameField == nil || box == nil) {
    XCTFail(@"%@", @"the inspector has no subreport section");
    return;
  }
  if ([box isHidden])
    XCTFail(@"%@", @"selecting a subreport should show its section");
  if (![[nameField stringValue] isEqualToString:@"Crates"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the section shows %@", [nameField stringValue]]);
  NSTextField *status = [inspector valueForKey:@"subreportStatusLabel"];
  if ([[status stringValue] length] == 0)
    XCTFail(@"%@", @"the section should say whether the report has been found");
}

// MS-RDL resolves the name against the naming report's folder, not the subreport's or the working directory.
- (void)testASubreportResolvesBesideTheReportThatNamesIt {
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:
                                                          [RDLReport emptyReportNamed:@"Master"]];
  RDLSubreport *sub = [[RDLSubreport alloc] init];
  sub.name = @"Detail";
  sub.reportName = @"Crates";
  [ctx.report.body.items addObject:sub];
  [ctx.selection selectItem:sub inBandWithKey:@"body"];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  if ([wc URLForSubreport:sub] != nil)
    XCTFail(@"%@", @"an unsaved report cannot resolve a subreport name");

  NSString *dir = [NSTemporaryDirectory()
      stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
  [[NSFileManager defaultManager] createDirectoryAtPath:dir
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:NULL];
  NSURL *master = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"Master.rdl"]];
  NSError *err = nil;
  if (![ctx.document saveToURL:master error:&err]) {
    XCTFail(@"%@", [NSString stringWithFormat:@"could not save: %@", err.localizedDescription]);
    return;
  }
  NSURL *resolved = [wc URLForSubreport:sub];
  NSString *want = [dir stringByAppendingPathComponent:@"Crates.rdl"];
  if (![[resolved path] isEqualToString:[[NSURL fileURLWithPath:want] path]])
    XCTFail(@"%@", [NSString stringWithFormat:@"resolved to %@, wanted %@", [resolved path], want]);
  [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
}

- (void)testTheParametersPanelOffersTheSubreportsOwnParameters {
  RDLReport *master = [RDLReport emptyReportNamed:@"Master"];
  RDLSubreport *sub = [[RDLSubreport alloc] init];
  sub.name = @"Detail";
  sub.reportName = @"Crates";
  RDLReport *definition = [RDLReport emptyReportNamed:@"Crates"];
  RDLParameter *shipment = [[RDLParameter alloc] init];
  shipment.name = @"Shipment";
  [definition.parameters addObject:shipment];
  sub.definition = definition;
  [master.body.items addObject:sub];

  RDLSubreportParametersEditor *editor =
      [RDLSubreportParametersEditor editorForSubreport:sub inReport:master];
  if (editor == nil) {
    XCTFail(@"%@", @"the parameters panel did not load");
    return;
  }
  [editor addParameter:nil];
  NSArray<RDLSubreportParameter *> *edited = [editor parameters];
  if ([edited count] != 1 || ![[edited firstObject].name isEqualToString:@"Shipment"])
    XCTFail(@"%@", [NSString stringWithFormat:
                                 @"adding a row should start on the parameter the subreport "
                                 @"declares and has not been given: %@", edited]);
  [[editor valueForKey:@"window"] close];
}

- (void)testTheOutlineTakesTheSelectionBackFromADatasetField {
  RDLReport *report = [RDLSamples harborManifest];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSTabView *centre = [wc valueForKey:@"centerTabView"];
  NSTabView *attributes = [wc valueForKey:@"attributeTabView"];
  RDLDatasetFieldsView *pane = [wc valueForKey:@"datasetFields"];
  NSOutlineView *outline = [wc valueForKey:@"outline"];
  id outlineSource = [wc valueForKey:@"outlineSource"];
  RDLDataSet *ds = [report dataSetNamed:@"Crates"];

  [wc datasetNavigator:[wc valueForKey:@"datasetNavigator"] didSelectDataSet:ds];
  [wc datasetFieldsView:pane didSelectField:[[ds fields] firstObject]];
  if (![[[centre selectedTabViewItem] identifier] isEqualToString:@"dataset"] ||
      [attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 1)
    XCTFail(@"%@", @"a dataset field should be showing before the outline is touched");

  NSInteger itemRow = -1;
  for (NSInteger row = 0; row < [outline numberOfRows] && itemRow < 0; row++) {
    id node = [outline itemAtRow:row];
    // RDLNodeItem is 2 in the outline's own kinds: report, band, item.
    if ([[node valueForKey:@"kind"] integerValue] == 2)
      itemRow = row;
  }
  if (itemRow < 0) {
    XCTFail(@"%@", @"the outline should list the report's items");
    return;
  }
  [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)itemRow]
       byExtendingSelection:NO];
  [outlineSource outlineViewSelectionDidChange:nil];

  if (ctx.selection.scope != RDLSelectionScopeItem || ctx.selection.item == nil)
    XCTFail(@"%@", @"clicking an item in the outline selects it");
  if (ctx.selection.datasetField != nil)
    XCTFail(@"%@", @"and lets go of the dataset field");
  if (![[[centre selectedTabViewItem] identifier] isEqualToString:@"preview"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the centre is showing %@",
                                              [[centre selectedTabViewItem] identifier]]);
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 0)
    XCTFail(@"%@", @"the inspector should be showing the item's own settings");
  if (![pane isHidden])
    XCTFail(@"%@", @"the dataset pane has nothing to do with the item now selected");

  [wc parameterNavigator:[wc valueForKey:@"parameterNavigator"]
      didSelectParameter:[report.parameters firstObject]];
  [outline deselectAll:nil];
  [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)itemRow]
       byExtendingSelection:NO];
  [outlineSource outlineViewSelectionDidChange:nil];
  if (ctx.selection.scope != RDLSelectionScopeItem || ctx.selection.parameter != nil)
    XCTFail(@"%@", @"the outline takes the selection back from a parameter");
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 0)
    XCTFail(@"%@", @"and the inspector shows the item");

  [wc dataSourceNavigator:[wc valueForKey:@"dataSourceNavigator"]
      didSelectDataSource:[report.dataSources firstObject]];
  [outline deselectAll:nil];
  [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)itemRow]
       byExtendingSelection:NO];
  [outlineSource outlineViewSelectionDidChange:nil];
  if (![[[centre selectedTabViewItem] identifier] isEqualToString:@"preview"])
    XCTFail(@"%@", [NSString stringWithFormat:@"after a data source, the centre is showing %@",
                                              [[centre selectedTabViewItem] identifier]]);
  if ([attributes indexOfTabViewItem:[attributes selectedTabViewItem]] != 0)
    XCTFail(@"%@", @"and the inspector shows the item");
}

// A hand-written XIB gives columns header cells but no header view to show them in.
- (void)testTablesShowTheirColumnHeadings {
  RDLReport *report = [RDLSamples harborManifest];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDataSet *ds = [report dataSetNamed:@"Crates"];

  NSMutableDictionary<NSString *, NSTableView *> *tables = [NSMutableDictionary dictionary];
  RDLDatasetFieldsView *fields =
      [[RDLDatasetFieldsView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) context:ctx];
  tables[@"the dataset's fields"] = [fields valueForKey:@"table"];
  tables[@"the data sources"] =
      [[[RDLDataSourceNavigator alloc] initWithFrame:NSMakeRect(0, 0, 220, 200) context:ctx]
          valueForKey:@"table"];
  tables[@"the datasets"] =
      [[[RDLDatasetNavigator alloc] initWithFrame:NSMakeRect(0, 0, 220, 300) context:ctx]
          valueForKey:@"table"];
  tables[@"the parameters"] =
      [[[RDLParameterNavigator alloc] initWithFrame:NSMakeRect(0, 0, 220, 200) context:ctx]
          valueForKey:@"table"];
  tables[@"the insert palette"] =
      [[[RDLInsertPalette alloc] initWithFrame:NSMakeRect(0, 0, 220, 300) context:ctx]
          valueForKey:@"table"];
  RDLFilterEditor *filters = [RDLFilterEditor editorForFilters:ds.filters
                                                         title:ds.name
                                                        fields:[ds fieldNames]
                                                        report:report];
  tables[@"the filters"] = [filters valueForKey:@"table"];

  for (NSString *what in tables) {
    NSTableView *table = tables[what];
    if ([table headerView] == nil) {
      XCTFail(@"%@", [NSString stringWithFormat:@"%@ has no column headings", what]);
      continue;
    }
    for (NSTableColumn *column in [table tableColumns])
      if ([[[column headerCell] stringValue] length] == 0)
        XCTFail(@"%@", [NSString stringWithFormat:@"a column of %@ is unnamed", what]);
  }
  [[filters valueForKey:@"window"] close];
}

// What the writer writes and the dataset table shows in its Source column.
- (void)testAFieldWithNoColumnOfItsOwnSaysWhichItReads {
  // A field with no DataField is what a hand-written report has; the samples spell every one out.
  RDLReport *report = [RDLReport emptyReportNamed:@"Crates"];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Crates";
  [ds setFieldNames:@[ @"Item", @"Qty" ]];
  [report.dataSets addObject:ds];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLField *item = [[ds fields] firstObject];
  if (item == nil || [item.dataField length]) {
    XCTFail(@"%@", @"a field declared by name alone has no DataField");
    return;
  }
  RDLFieldInspectorView *inspector =
      [[RDLFieldInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 260, 400) context:ctx];
  [inspector showField:item ofDataSet:ds];
  NSTextField *dataField = [inspector valueForKey:@"dataFieldField"];
  if ([[dataField stringValue] length] != 0)
    XCTFail(@"%@", @"nothing was declared, so nothing is shown as declared");
  if (![[[dataField cell] placeholderString] isEqualToString:@"Item"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the box should say it reads Item; it says '%@'",
                                              [[dataField cell] placeholderString]]);
  if (![[RDLDatasetFieldsView sourceOfField:item] isEqualToString:@"Item"])
    XCTFail(@"%@", @"the dataset table shows the same column");
}

- (void)testTheColumnBoxSaysAnXMLColumnMayBeAnXPath {
  RDLReport *report = [RDLReport emptyReportNamed:@"Orders"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Doc";
  source.dataProvider = @"XML";
  source.connectString = @"xmldoc=orders.xml";
  [report.dataSources addObject:source];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Orders";
  ds.dataSourceName = @"Doc";
  [ds setFieldNames:@[ @"No" ]];
  [report.dataSets addObject:ds];
  [report resolveDataSources];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLFieldInspectorView *inspector =
      [[RDLFieldInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 260, 400) context:ctx];
  [inspector showField:[[ds fields] firstObject] ofDataSet:ds];
  NSTextField *hint = [inspector valueForKey:@"kindHint"];
  if ([[hint stringValue] rangeOfString:@"XPath"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"over XML the box should mention XPath; it says '%@'",
                                              [hint stringValue]]);
  source.dataProvider = @"JSON";
  [inspector showField:[[ds fields] firstObject] ofDataSet:ds];
  if ([[hint stringValue] rangeOfString:@"XPath"].location != NSNotFound)
    XCTFail(@"%@", @"a JSON column is not an XPath");
}

- (void)testParametersAreAskedForAsAReportServerAsks {
  RDLReport *report = [RDLReport emptyReportNamed:@"Served"];
  RDLDataSet *regions = [[RDLDataSet alloc] init];
  regions.name = @"Regions";
  regions.rows = @[ @{ @"Code" : @"N", @"Name" : @"North" }, @{ @"Code" : @"S", @"Name" : @"South" } ];
  [report.dataSets addObject:regions];
  RDLParameter * (^parameter)(NSString *, NSString *) = ^RDLParameter *(NSString *name, NSString *prompt) {
    RDLParameter *p = [[RDLParameter alloc] init];
    p.name = name;
    p.prompt = prompt;
    p.dataType = RDLParameterDataTypeString;
    p.defaultValue = [RDLValue literal:@"x"];
    [report.parameters addObject:p];
    return p;
  };
  RDLParameter *region = parameter(@"Region", @"Which region?");
  region.defaultValue = [RDLValue literal:@"S"];
  region.validValuesReference = [[RDLDataSetReference alloc] init];
  region.validValuesReference.dataSetName = @"Regions";
  region.validValuesReference.valueField = @"Code";
  region.validValuesReference.labelField = @"Name";
  parameter(@"Secret", @"Secret").hidden = YES;
  parameter(@"Internal", nil);
  RDLParameter *copies = parameter(@"Copies", @"How many copies?");
  copies.dataType = RDLParameterDataTypeInteger;
  copies.defaultValue = nil;
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  if ([doc.paramValues count])
    XCTFail(@"%@", [NSString stringWithFormat:@"nothing has been given yet: %@", doc.paramValues]);
  RDLDataView *pane = [[RDLDataView alloc] initWithFrame:NSMakeRect(0, 0, 260, 400) document:doc];
  [pane reload];

  NSMutableArray<NSString *> *texts = [NSMutableArray array];
  NSPopUpButton *chooser = nil;
  for (NSView *v in RDLEveryViewUnder(pane)) {
    if ([v isKindOfClass:[NSPopUpButton class]])
      chooser = (NSPopUpButton *)v;
    else if ([v isKindOfClass:[NSTextField class]])
      [texts addObject:[(NSTextField *)v stringValue]];
  }
  if ([texts containsObject:@"Secret"] || [texts containsObject:@"Internal"] || ![texts containsObject:@"Which region?"])
    XCTFail(@"%@", [NSString stringWithFormat:@"asked for the wrong parameters: %@", texts]);
  if (![[chooser itemTitles] isEqual:(@[ @"North", @"South" ])] || ![[chooser titleOfSelectedItem] isEqualToString:@"South"])
    XCTFail(@"%@", [NSString stringWithFormat:@"the list should be the dataset's, by label, on the default: %@ %@",
                                              [chooser itemTitles], [chooser titleOfSelectedItem]]);
  BOOL said = NO;
  for (NSString *text in texts)
    if ([text rangeOfString:@"'Copies' parameter is missing a value"].location != NSNotFound)
      said = YES;
  if (!said)
    XCTFail(@"%@", [NSString stringWithFormat:@"what is wrong should be said beside it: %@", texts]);
  [chooser selectItemWithTitle:@"North"];
  [pane paramChanged:chooser];
  if (![doc.paramValues[@"Region"] isEqualToString:@"N"])
    XCTFail(@"%@", [NSString stringWithFormat:@"choosing a label should give its value: %@", doc.paramValues]);

  NSURL *out = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"RDLServedExport.html"]];
  NSError *error = nil;
  if ([doc exportUsingBackend:[RDLGenerator backendNamed:@"HTML"] toURL:out error:&error] ||
      [error.localizedDescription rangeOfString:@"'Copies'"].location == NSNotFound)
    XCTFail(@"%@", [NSString stringWithFormat:@"export should refuse a missing value: %@", error]);
  [doc setParamValue:@"2" forName:@"Copies"];
  if (![doc exportUsingBackend:[RDLGenerator backendNamed:@"HTML"] toURL:out error:&error])
    XCTFail(@"%@", [NSString stringWithFormat:@"with the value given, export should go ahead: %@", error]);
  [[NSFileManager defaultManager] removeItemAtURL:out error:NULL];
}

- (void)testAParameterGivenInTheDesignerReachesTheQuery {
  RDLReport *report = [RDLReport emptyReportNamed:@"Narrowed"];
  RDLDataSource *people = [[RDLDataSource alloc] init];
  people.name = @"People";
  people.dataProvider = @"JSON";
  people.connectString = RDLConnectionString(@{
    @"jsondata" : @"{\"Rows\":[{\"Region\":\"N\",\"Name\":\"Ann\"},{\"Region\":\"S\",\"Name\":\"Bo\"},{\"Region\":\"S\",\"Name\":\"Cy\"}]}"
  });
  [report.dataSources addObject:people];
  RDLDataSet *rows = [[RDLDataSet alloc] init];
  rows.name = @"Rows";
  rows.dataSourceName = @"People";
  rows.commandText = @"=\"$.Rows[?(@.Region=='\" & Parameters!Region.Value & \"')]\"";
  [report.dataSets addObject:rows];
  RDLParameter *region = [[RDLParameter alloc] init];
  region.name = @"Region";
  region.prompt = @"Region";
  region.dataType = RDLParameterDataTypeString;
  region.defaultValue = [RDLValue literal:@"S"];
  [report.parameters addObject:region];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  [doc bindDataSourcesFetchingRemote:NO notes:NULL error:NULL];
  if ([rows.rows count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"read with the default, S: %lu rows", (unsigned long)[rows.rows count]]);
  [doc setParamValue:@"N" forName:@"Region"];
  if ([rows.rows count] != 1)
    XCTFail(@"%@", [NSString stringWithFormat:@"given N, the query should narrow: %lu rows", (unsigned long)[rows.rows count]]);
}


#pragma mark - A tablix is edited cell by cell

static RDLTablix *RDLFirstTablixOf(RDLReport *report) {
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLTablix class]])
      return (RDLTablix *)item;
  return nil;
}

static NSArray<NSString *> *RDLHeadingsOf(RDLTablix *tablix) {
  NSMutableArray<NSString *> *headings = [NSMutableArray array];
  for (RDLTablixCell *cell in tablix.tablixBody.rows.firstObject.cells)
    [headings addObject:[cell.item isKindOfClass:[RDLTextbox class]] ? [(RDLTextbox *)cell.item textAsWritten] : @""];
  return headings;
}

static NSPoint RDLCanvasPointOfCell(RDLTablix *tablix, NSRect itemRect, NSUInteger bodyRow, NSUInteger bodyColumn,
                                    CGFloat zoom) {
  NSRect cell = [RDLTablixGeometry cellRectOf:tablix
                                     itemRect:itemRect
                                          row:[RDLTablixGeometry gridRowOf:tablix forBodyRow:bodyRow]
                                       column:[RDLTablixGeometry gridColumnOf:tablix forBodyColumn:bodyColumn]];
  return NSMakePoint(NSMidX(cell), NSMidY(cell));
}

// The outline counts in the body, the grid does not; a crosstab puts headings and header columns first.
- (void)testTheOutlineSelectsAnEmptyCellWhereItIsInTheGrid {
  RDLReport *report = [RDLSamples regionalSales];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  if ([wc window] == nil) {
    XCTFail(@"%@", @"the designer window did not load");
    return;
  }
  NSOutlineView *outline = [wc valueForKey:@"outline"];
  id outlineSource = [wc valueForKey:@"outlineSource"];
  RDLTablix *matrix = RDLFirstTablixOf(report);
  NSUInteger bodyRow = [matrix.tablixBody.rows count] - 1, bodyColumn = [matrix.tablixBody.columns count] - 1;
  if ([RDLTablixGeometry headerRowCountOf:matrix] == 0 && [RDLTablixGeometry headerColumnCountOf:matrix] == 0) {
    XCTFail(@"%@", @"the crosstab should have heading rows or header columns ahead of its body");
    return;
  }
  RDLTablixCell *cell = matrix.tablixBody.rows[bodyRow].cells[bodyColumn];
  [ctx.editor setItem:nil inCell:cell ofTablix:matrix];
  NSInteger nodeRow = -1;
  for (NSInteger row = 0; row < [outline numberOfRows] && nodeRow < 0; row++) {
    id node = [outline itemAtRow:row];
    if ([node valueForKey:@"tablix"] == matrix && [node valueForKey:@"item"] == nil &&
        [[node valueForKey:@"row"] integerValue] == (NSInteger)bodyRow &&
        [[node valueForKey:@"column"] integerValue] == (NSInteger)bodyColumn)
      nodeRow = row;
    if ([outline isExpandable:node])
      [outline expandItem:node];
  }
  if (nodeRow < 0) {
    XCTFail(@"%@", @"the emptied cell should be in the outline");
    return;
  }
  [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)nodeRow] byExtendingSelection:NO];
  [outlineSource outlineViewSelectionDidChange:nil];
  NSInteger wantRow = (NSInteger)[RDLTablixGeometry gridRowOf:matrix forBodyRow:bodyRow];
  NSInteger wantColumn = (NSInteger)[RDLTablixGeometry gridColumnOf:matrix forBodyColumn:bodyColumn];
  if (ctx.selection.scope != RDLSelectionScopeTablixCell || ctx.selection.cellRow != wantRow ||
      ctx.selection.cellColumn != wantColumn)
    XCTFail(@"the outline should select grid row %ld, column %ld, not %ld, %ld", (long)wantRow, (long)wantColumn,
            (long)ctx.selection.cellRow, (long)ctx.selection.cellColumn);
  if ([RDLItemFactory insertionPointInReport:report selection:ctx.selection].cell != cell)
    XCTFail(@"%@", @"what is inserted next should go in the cell picked");
}

- (void)testDoubleClickingACellEditsWhatIsInIt {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  NSRect rect = NSZeroRect;
  if (![[canvas geometry] findRectOfItem:tablix rect:&rect] || [tablix.tablixBody.rows count] < 2 ||
      [tablix.tablixBody.columns count] < 2) {
    XCTFail(@"%@", @"the invoice should have a table of two rows and columns or more on the canvas");
    return;
  }
  RDLItem *content = tablix.tablixBody.rows[1].cells[1].item;
  RDLItem *beside = tablix.tablixBody.rows[1].cells[0].item;
  if (![content isKindOfClass:[RDLTextbox class]]) {
    XCTFail(@"%@", @"the invoice's second row should have a textbox in its second column");
    return;
  }
  NSPoint p = RDLCanvasPointOfCell(tablix, rect, 1, 1, ctx.zoom);
  [canvas mouseDown:RDLMouseEventInView(canvas, p, NSEventTypeLeftMouseDown, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, p, NSEventTypeLeftMouseUp, 1)];
  [canvas mouseDown:RDLMouseEventInView(canvas, p, NSEventTypeLeftMouseDown, 2)];
  [canvas mouseUp:RDLMouseEventInView(canvas, p, NSEventTypeLeftMouseUp, 2)];
  RDLInPlaceEditor *editor = [canvas valueForKey:@"inPlaceEditor"];
  if (editor.editingItem != content) {
    XCTFail(@"the double-click should edit the cell's textbox, not %@", editor.editingItem);
    return;
  }
  NSMutableArray<RDLItem *> *boxes = [NSMutableArray array];
  for (RDLTablixRow *row in tablix.tablixBody.rows)
    for (RDLTablixCell *each in row.cells)
      if ([each.item isKindOfClass:[RDLTextbox class]])
        [boxes addObject:each.item];
  RDLItem *next = boxes[([boxes indexOfObjectIdenticalTo:content] + 1) % [boxes count]];

  NSTextField *field = [editor valueForKey:@"editorField"];
  [field setStringValue:@"=Fields!Edited.Value"];
  NSNotification *tab = [NSNotification notificationWithName:NSControlTextDidEndEditingNotification
                                                      object:field
                                                    userInfo:@{ @"NSTextMovement" : @(NSTabTextMovement) }];
  [editor performSelector:@selector(controlTextDidEndEditing:) withObject:tab];
  if (![[(RDLTextbox *)content value].source isEqualToString:@"=Fields!Edited.Value"])
    XCTFail(@"the cell's textbox should say what was typed, not %@", [(RDLTextbox *)content value]);
  if (tablix.tablixBody.rows[1].cells[0].item != beside || tablix.tablixBody.rows[1].cells[1].item != content)
    XCTFail(@"%@", @"editing a cell should leave the table as it was, not rebuild it");
  if (editor.editingItem != next)
    XCTFail(@"Tab should go on to the next textbox, %@, not %@", next.name, editor.editingItem.name);
  [editor commit];

  [editor beginEditingItem:tablix];
  if (editor.editingItem == nil || [report cellContainingItem:editor.editingItem tablix:NULL] == nil)
    XCTFail(@"%@", @"Return on a table should edit the textbox in its first cell");
  [editor commit];
}

- (void)testTheTablixMenuSetsAColumnsAndARowsOwnSettings {
  RDLReport *report = [RDLSamples workshopByFinish];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  NSUInteger gridColumn = [RDLTablixGeometry headerColumnCountOf:tablix];
  NSUInteger gridRow = [RDLTablixGeometry headerRowCountOf:tablix];
  NSMenu *menu = [canvas tablixMenuForGridRow:(NSInteger)gridRow gridColumn:(NSInteger)gridColumn item:tablix];
  NSMutableArray<NSMenu *> *pending = [NSMutableArray arrayWithObject:menu];
  while ([pending count]) {
    NSMenu *each = [pending lastObject];
    [pending removeLastObject];
    for (NSMenuItem *mi in [each itemArray]) {
      if ([mi hasSubmenu])
        [pending addObject:[mi submenu]];
      else if (![mi isSeparatorItem] && ([mi target] != canvas || [mi action] == NULL))
        XCTFail(@"%@ should be connected to the canvas", [mi title]);
    }
  }
  for (NSString *heading in @[ @"This Column", @"This Row" ]) {
    NSMenu *sub = [[menu itemWithTitle:heading] submenu];
    NSMenuItem *repeat = [sub itemWithTitle:@"Repeat on Each Page"];
    if (repeat == nil) {
      XCTFail(@"the menu should offer %@ with a Repeat on Each Page item", heading);
      continue;
    }
    BOOL columns = [heading isEqualToString:@"This Column"];
    RDLTablixHierarchy *hierarchy = columns ? tablix.columnHierarchy : tablix.rowHierarchy;
    NSUInteger line = columns ? [RDLTablixGeometry bodyColumnOf:tablix forGridColumn:gridColumn]
                              : (NSUInteger)[RDLTablixGeometry bodyRowOf:tablix forGridRow:gridRow];
    BOOL was = [hierarchy leafMembers][line].repeatOnNewPage;
    if (([repeat state] == NSOnState) != was)
      XCTFail(@"%@'s item should show what the member does now", heading);
    [NSApp sendAction:[repeat action] to:[repeat target] from:repeat];
    if ([hierarchy leafMembers][line].repeatOnNewPage == was)
      XCTFail(@"choosing the item should change %@'s repeating", heading);
  }
}

// Key bindings send Escape as a command made from its name (complete: on GNUstep), not always == @selector().
- (void)testEscapeGivesAnInPlaceEditUp {
  RDLReport *report = [RDLSamples regionalSales];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLItem *corner = [RDLTablixGeometry itemOf:RDLFirstTablixOf(report) inRow:0 column:0];
  if (![corner isKindOfClass:[RDLTextbox class]]) {
    XCTFail(@"%@", @"the matrix should have a text box in its corner");
    return;
  }
  NSString *was = [(RDLTextbox *)corner value].source;
#ifdef GNUSTEP
  NSArray<NSString *> *escapes = @[ @"cancelOperation:", @"complete:" ];
#else
  NSArray<NSString *> *escapes = @[ @"cancelOperation:" ];
#endif
  RDLInPlaceEditor *editor = [canvas valueForKey:@"inPlaceEditor"];
  for (NSString *escape in escapes) {
    [editor beginEditingItem:corner];
    if (!editor.isEditing) {
      XCTFail(@"%@", @"the corner's text box should be edited");
      return;
    }
    NSTextField *field = [editor valueForKey:@"editorField"];
    [field setStringValue:@"Typed, then given up"];
    BOOL taken = [(id<NSTextFieldDelegate>)editor control:field textView:nil
                                       doCommandBySelector:NSSelectorFromString(escape)];
    if (!taken || editor.isEditing)
      XCTFail(@"%@ should end the edit", escape);
    if (![[(RDLTextbox *)corner value].source isEqualToString:was])
      XCTFail(@"%@ should leave the text box as it was, not %@", escape, [(RDLTextbox *)corner value]);
  }
}

- (void)testTheCornerIsTypedIntoInPlace {
  RDLReport *report = [RDLSamples regionalSales];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *matrix = RDLFirstTablixOf(report);
  RDLItem *corner = [RDLTablixGeometry itemOf:matrix inRow:0 column:0];
  RDLItem *first = nil;
  for (RDLTablixRow *row in matrix.tablixBody.rows)
    for (RDLTablixCell *cell in row.cells)
      if (first == nil && [cell.item isKindOfClass:[RDLTextbox class]])
        first = cell.item;
  if (![corner isKindOfClass:[RDLTextbox class]] || first == nil) {
    XCTFail(@"%@", @"the matrix should have a text box in its corner and its body");
    return;
  }
  RDLInPlaceEditor *editor = [canvas valueForKey:@"inPlaceEditor"];
  [editor beginEditingItem:corner];
  if (editor.editingItem != corner) {
    XCTFail(@"the corner's text box should be edited, not %@", editor.editingItem);
    return;
  }
  NSTextField *field = [editor valueForKey:@"editorField"];
  [field setStringValue:@"Where \\ When"];
  NSNotification *tab = [NSNotification notificationWithName:NSControlTextDidEndEditingNotification
                                                      object:field
                                                    userInfo:@{ @"NSTextMovement" : @(NSTabTextMovement) }];
  [editor performSelector:@selector(controlTextDidEndEditing:) withObject:tab];
  if (![[(RDLTextbox *)corner value].source isEqualToString:@"Where \\ When"])
    XCTFail(@"the corner should say what was typed, not %@", [(RDLTextbox *)corner value]);
  if (editor.editingItem != first)
    XCTFail(@"Tab should go on from the corner to %@, not %@", first.name, editor.editingItem.name);
  NSNotification *back = [NSNotification notificationWithName:NSControlTextDidEndEditingNotification
                                                       object:[editor valueForKey:@"editorField"]
                                                     userInfo:@{ @"NSTextMovement" : @(NSBacktabTextMovement) }];
  [editor performSelector:@selector(controlTextDidEndEditing:) withObject:back];
  if (editor.editingItem != corner)
    XCTFail(@"Shift-Tab should come back to the corner, not %@", editor.editingItem.name);
  [editor commit];
}

- (void)testDraggingAColumnBorderResizesTheColumn {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:tablix rect:&rect];
  CGFloat was = tablix.tablixBody.columns[0].width;
  CGFloat border = NSMinX(rect);
  NSUInteger headers = [RDLTablixGeometry headerColumnCountOf:tablix];
  for (NSUInteger c = 0; c <= headers; c++)
    border += [RDLTablixGeometry widthOfBodyColumn:c of:tablix];
  CGFloat y = NSMinY(rect) + 4;
  CGFloat moved = 0.33 * RDLPointsPerInch * ctx.zoom;
  [canvas mouseDown:RDLMouseEventInView(canvas, NSMakePoint(border, y), NSEventTypeLeftMouseDown, 1)];
  [canvas mouseDragged:RDLMouseEventInView(canvas, NSMakePoint(border + moved, y), NSEventTypeLeftMouseDragged, 1)];
  [canvas mouseUp:RDLMouseEventInView(canvas, NSMakePoint(border + moved, y), NSEventTypeLeftMouseUp, 1)];
  CGFloat want = [RDLEditor snap:was + 0.33];
  if (fabs(tablix.tablixBody.columns[0].width - want) > 1e-6)
    XCTFail(@"the column should be %.3fin wide, not %.3f", want, tablix.tablixBody.columns[0].width);
  if ([[tablix structuralProblems] count] || [ctx.document.undoManager groupingLevel] != 0)
    XCTFail(@"%@", @"the drag should leave the table consistent and the undo stack closed");
  [ctx.document.undoManager undo];
  if (fabs(tablix.tablixBody.columns[0].width - was) > 1e-6)
    XCTFail(@"%@", @"one undo should put the column back");
}

- (void)testTheMenuOfWhatIsInACellActsOnItsTable {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:tablix rect:&rect];
  NSPoint p = RDLCanvasPointOfCell(tablix, rect, 1, 1, ctx.zoom);
  NSMenu *menu = [canvas menuForEvent:RDLMouseEventInView(canvas, p, NSEventTypeRightMouseDown, 1)];
  NSMenuItem *insert = [menu itemWithTitle:@"Insert Column After"];
  if (insert == nil || [[insert representedObject] valueForKey:@"tablix"] != tablix) {
    XCTFail(@"the menu of a cell's item should offer its table's columns: %@", [menu itemArray]);
    return;
  }
  if ([menu itemWithTitle:@"Edit Rich Text…"] == nil)
    XCTFail(@"%@", @"and what the textbox itself offers");
  NSUInteger columns = [tablix.tablixBody.columns count];
  [NSApp sendAction:[insert action] to:[insert target] from:insert];
  if ([tablix.tablixBody.columns count] != columns + 1 || [[tablix structuralProblems] count])
    XCTFail(@"%@", @"Insert Column After should insert a column into the cell's table");
}

- (void)testHoveringOverACellNamesItInTheGrid {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:tablix rect:&rect];
  NSPoint p = RDLCanvasPointOfCell(tablix, rect, 1, 1, ctx.zoom);
  [canvas mouseMoved:RDLMouseEventInView(canvas, p, NSEventTypeMouseMoved, 0)];
  RDLCanvasInteraction *interaction = [canvas valueForKey:@"interaction"];
  NSInteger wantRow = (NSInteger)[RDLTablixGeometry gridRowOf:tablix forBodyRow:1];
  NSInteger wantColumn = (NSInteger)[RDLTablixGeometry gridColumnOf:tablix forBodyColumn:1];
  if (interaction.hoverTablix != tablix || interaction.hoverRow != wantRow || interaction.hoverColumn != wantColumn)
    XCTFail(@"the hovered cell should be grid row %ld, column %ld, not %ld, %ld", (long)wantRow, (long)wantColumn,
            (long)interaction.hoverRow, (long)interaction.hoverColumn);
}


- (void)testTheMenuOfACellAddsGroupsAndTotals {
  RDLReport *report = [RDLSamples workshopByFinish];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDesignerWindow *wc = [[RDLDesignerWindow alloc] initWithContext:ctx];
  RDLCanvasView *canvas = [wc valueForKey:@"canvas"];
  RDLTablix *tablix = RDLFirstTablixOf(report);
  RDLTablixMember *(^firstGroup)(void) = ^RDLTablixMember * {
    for (RDLTablixMember *m in tablix.rowHierarchy.members)
      if ([m.groupExpressions count] && m.header != nil)
        return m;
    return nil;
  };
  RDLTablixMember *group = firstGroup();
  NSString *field = [[[report dataSetNamed:tablix.dataSetName] fieldNames] firstObject];
  if (group == nil || field == nil || [[tablix structuralProblems] count]) {
    XCTFail(@"the workshop sample should be a consistent table grouped with a header: %@",
            [tablix structuralProblems]);
    return;
  }
  [ctx.selection selectItem:tablix inBandWithKey:@"body"];
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:tablix rect:&rect];
  NSUInteger first = [tablix.rowHierarchy leafRangeOfMember:group].location;
  NSUInteger headerColumn = [tablix.rowHierarchy headerLevelOfMember:group];
  NSRect header = [RDLTablixGeometry cellRectOf:tablix
                                       itemRect:rect
                                            row:[RDLTablixGeometry gridRowOf:tablix forBodyRow:first]
                                         column:headerColumn];
  NSMenu *menu = [canvas menuForEvent:RDLMouseEventInView(canvas, NSMakePoint(NSMidX(header), NSMidY(header)),
                                                          NSEventTypeRightMouseDown, 1)];
  NSMenu *rowGroup = [[menu itemWithTitle:@"Row Group"] submenu];
  NSMenuItem *total = [rowGroup itemWithTitle:@"Add Total After"];
  if (total == nil || [[total representedObject] valueForKey:@"member"] != group ||
      [rowGroup itemWithTitle:@"Group Properties…"] == nil) {
    XCTFail(@"the menu of a group's header should offer that group's commands: %@", [menu itemArray]);
    return;
  }
  NSUInteger members = [tablix.rowHierarchy.members count];
  [NSApp sendAction:[total action] to:[total target] from:total];
  if ([tablix.rowHierarchy.members count] != members + 1 || [[tablix structuralProblems] count])
    XCTFail(@"%@", @"Add Total After should put a total beside the group");
  [ctx.document.undoManager undo];

  group = firstGroup();
  RDLTablixMember *details = [tablix.rowHierarchy pathToLeaf:first].lastObject;
  NSUInteger depth = [[tablix.rowHierarchy pathToMember:details] count];
  NSRect cell = [RDLTablixGeometry cellRectOf:tablix
                                     itemRect:rect
                                          row:[RDLTablixGeometry gridRowOf:tablix forBodyRow:first]
                                       column:[RDLTablixGeometry gridColumnOf:tablix forBodyColumn:0]];
  menu = [canvas menuForEvent:RDLMouseEventInView(canvas, NSMakePoint(NSMidX(cell), NSMidY(cell)),
                                                  NSEventTypeRightMouseDown, 1)];
  rowGroup = [[menu itemWithTitle:@"Row Group"] submenu];
  NSMenuItem *parent = [[[rowGroup itemWithTitle:@"Add Parent Group"] submenu] itemWithTitle:field];
  NSMenuItem *column = [[[[[menu itemWithTitle:@"Column Group"] submenu] itemWithTitle:@"Add Parent Group"] submenu]
      itemWithTitle:field];
  if (parent == nil || [[parent representedObject] valueForKey:@"member"] != details || column == nil) {
    XCTFail(@"the menu of a detail cell should offer groups around it on the dataset's fields: %@", [menu itemArray]);
    return;
  }
  if ([rowGroup itemWithTitle:@"Add Child Group"] != nil || [rowGroup itemWithTitle:@"Add Total After"] != nil)
    XCTFail(@"%@", @"the details group groups on nothing, so nothing goes inside it or totals it");
  [NSApp sendAction:[parent action] to:[parent target] from:parent];
  if ([[tablix.rowHierarchy pathToMember:details] count] != depth + 1 || [[tablix structuralProblems] count])
    XCTFail(@"%@", @"the field picked should group the details' rows");
  [NSApp sendAction:[column action] to:[column target] from:column];
  if ([[tablix.columnHierarchy headerLevelSizes] count] != 1 || [[tablix structuralProblems] count])
    XCTFail(@"%@", @"and the column group should head the first column");
}


// MS-RDL: a parameter is asked for when it has a Prompt, even an empty one.
- (void)testAParameterCanBeAskedForWithNoWords {
  RDLReport *report = [RDLReport emptyReportNamed:@"Params"];
  RDLParameter *p = [[RDLParameter alloc] init];
  p.name = @"Culture";
  p.dataType = RDLParameterDataTypeString;
  p.prompt = @"Which culture?";
  [report.parameters addObject:p];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterInspectorView *inspector =
      [[RDLParameterInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 280, 400) context:ctx];
  [inspector showParameter:p];
  NSButton *asked = [inspector valueForKey:@"promptCheck"];
  NSTextField *promptField = [inspector valueForKey:@"promptField"];
  if ([asked state] != NSOnState || ![promptField isEnabled]) {
    XCTFail(@"%@", @"a parameter with a prompt is asked for");
    return;
  }

  [promptField setStringValue:@""];
  [inspector changed:promptField];
  if (p.prompt == nil || [p.prompt length])
    XCTFail(@"clearing the words should leave an empty prompt, not %@", p.prompt ?: @"(none)");

  [asked setState:NSOffState];
  [inspector changed:asked];
  if (p.prompt != nil)
    XCTFail(@"unticking should take the prompt away, not leave %@", p.prompt);
  [inspector showParameter:p];
  if ([[inspector valueForKey:@"promptCheck"] state] != NSOffState || [promptField isEnabled])
    XCTFail(@"%@", @"a parameter that is not asked for shows as one");
  [asked setState:NSOnState];
  [inspector changed:asked];
  if (p.prompt == nil)
    XCTFail(@"%@", @"ticking it should ask for it again");
}

// The file holds the dataset reference, so typed values could never be written.
- (void)testAParameterReadingADatasetIsShownReadOnly {
  RDLReport *report = [RDLReport emptyReportNamed:@"Params"];
  RDLParameter *p = [[RDLParameter alloc] init];
  p.name = @"Region";
  p.dataType = RDLParameterDataTypeString;
  p.prompt = @"Which region?";
  RDLDataSetReference *defaults = [[RDLDataSetReference alloc] init];
  defaults.dataSetName = @"Regions";
  defaults.valueField = @"Code";
  p.defaultValuesReference = defaults;
  RDLDataSetReference *valid = [[RDLDataSetReference alloc] init];
  valid.dataSetName = @"Regions";
  valid.valueField = @"Code";
  valid.labelField = @"Name";
  p.validValuesReference = valid;
  [report.parameters addObject:p];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLParameterInspectorView *inspector =
      [[RDLParameterInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 280, 400) context:ctx];
  [inspector showParameter:p];
  NSTextField *defaultField = [inspector valueForKey:@"defaultField"];
  NSTextView *validText = [inspector valueForKey:@"validText"];
  NSTextField *reference = [inspector valueForKey:@"referenceLabel"];
  if ([defaultField isEnabled] || [validText isEditable] || [[inspector valueForKey:@"validValuesButton"] isEnabled] ||
      [[inspector valueForKey:@"defaultsButton"] isEnabled])
    XCTFail(@"%@", @"values that come from a dataset are not typed over");
  if ([[defaultField stringValue] rangeOfString:@"Regions"].location == NSNotFound ||
      [[validText string] rangeOfString:@"Name"].location == NSNotFound ||
      [[reference stringValue] length] == 0)
    XCTFail(@"the pane should say what it reads: %@ / %@ / %@", [defaultField stringValue],
            [validText string], [reference stringValue]);

  [defaultField setStringValue:@"North"];
  [validText setString:@"North\nSouth"];
  [inspector changed:defaultField];
  if ([p.defaultValues count] || [p.validValues count] || p.defaultValuesReference != defaults)
    XCTFail(@"%@", @"a reference should not be overwritten by what the pane shows");
}


// A missing type showed as Column, and the next edit wrote Column back.
- (void)testTheChartTypePopupOffersEveryType {
  RDLReport *report = [RDLReport emptyReportNamed:@"Charts"];
  RDLChart *chart = [[RDLChart alloc] init];
  chart.name = @"Prices";
  chart.chartType = RDLChartTypeStock;
  chart.categoryField = @"Day";
  chart.valueField = @"Close";
  [report.body.items addObject:chart];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.selection selectItem:chart inBandWithKey:@"body"];
  RDLInspectorView *inspector =
      [[RDLInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 263, 700) context:ctx];
  [inspector reload];
  NSPopUpButton *kinds = [inspector valueForKey:@"chartKindPop"];
  if ([kinds numberOfItems] != (NSInteger)RDLChartTypeRadar)
    XCTFail(@"the popup should offer every type, not %ld", (long)[kinds numberOfItems]);
  if (![[kinds titleOfSelectedItem] isEqualToString:RDLStringFromChartType(RDLChartTypeStock)])
    XCTFail(@"a stock chart should show as Stock, not %@", [kinds titleOfSelectedItem]);

  NSTextField *title = [inspector valueForKey:@"titleField"];
  [title setStringValue:@"Closing prices"];
  [inspector changed:title];
  if (chart.chartType != RDLChartTypeStock)
    XCTFail(@"editing the title retyped the chart as %@", RDLStringFromChartType(chart.chartType));
  if (![chart.title isEqualToString:@"Closing prices"])
    XCTFail(@"%@", @"and the title should have been written");
}

// Saving once overwrote a typed name with the file's basename.
- (void)testSavingNamesOnlyANamelessReport {
  RDLReport *report = [RDLReport emptyReportNamed:@""];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  [doc setFileURL:[NSURL fileURLWithPath:@"/tmp/rdlkit-quarterly.rdl"]];
  if (![report.name isEqualToString:@"rdlkit-quarterly"])
    XCTFail(@"a report with no name should take the file's, not %@", report.name);

  report.name = @"Quarterly sales";
  [doc setFileURL:[NSURL fileURLWithPath:@"/tmp/rdlkit-quarterly-2.rdl"]];
  if (![report.name isEqualToString:@"Quarterly sales"])
    XCTFail(@"saving should leave a named report alone, not rename it to %@", report.name);
}

// Read as NSDocumentController reads, naming the file first, so data beside it is found.
- (void)testAnOpenedReportIsItsFile {
  NSURL *url = [RDLSamples URLForSampleWithId:@"HarborDispatch"];
  if (url == nil)
    url = [NSURL fileURLWithPath:[[[RDLSourceDirectory() stringByDeletingLastPathComponent]
        stringByAppendingPathComponent:@"RDLDesigner/Samples"]
        stringByAppendingPathComponent:@"HarborDispatch.rdl"]];
  NSError *error = nil;
  RDLDocument *doc = [[RDLDocument alloc] initWithContentsOfURL:url ofType:@"rdl" error:&error];
  XCTAssertNotNil(doc, @"%@", error);
  XCTAssertEqualObjects([[doc.fileURL URLByStandardizingPath] path], [[url URLByStandardizingPath] path]);
  // With or without the extension, as the Finder's setting has it.
  XCTAssertTrue([[doc displayName] hasPrefix:@"HarborDispatch"], @"titled %@", [doc displayName]);
  XCTAssertFalse([doc isDocumentEdited]);

  NSArray<NSString *> *notes = nil;
  [doc bindDataSourcesFetchingRemote:NO notes:&notes error:NULL];
  for (NSString *note in notes)
    XCTAssertTrue([note rangeOfString:@"could not"].location == NSNotFound, @"%@", note);
  XCTAssertTrue([[doc.report dataSetNamed:@"Shipments"].rows count] > 0,
                @"the data beside the report should have been read");

  XCTAssertTrue([doc revertToContentsOfURL:url ofType:@"rdl" error:&error], @"%@", error);
  XCTAssertEqualObjects([[doc.fileURL URLByStandardizingPath] path], [[url URLByStandardizingPath] path]);
}

// It used to read as JSON, so touching any control rewrote the provider.
- (void)testAnUnknownDataProviderIsShownReadOnly {
  RDLReport *report = [RDLReport emptyReportNamed:@"Sales"];
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = @"Warehouse";
  source.dataProvider = @"SQL";
  source.connectString = @"Data Source=db;Initial Catalog=Sales";
  [report.dataSources addObject:source];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDataSourceView *pane = [[RDLDataSourceView alloc] initWithFrame:NSMakeRect(0, 0, 280, 400) context:ctx];
  pane.dataSource = source;
  [pane reload];
  NSPopUpButton *kinds = [pane valueForKey:@"typePop"];
  NSTextField *summary = [pane valueForKey:@"summaryLabel"];
  if ([kinds isEnabled])
    XCTFail(@"%@", @"a provider this pane does not model is not chosen from its list");
  if ([[summary stringValue] rangeOfString:@"SQL"].location == NSNotFound ||
      [[summary stringValue] rangeOfString:@"Initial Catalog=Sales"].location == NSNotFound)
    XCTFail(@"the pane should say what the file has: %@", [summary stringValue]);

  [pane changed:kinds];
  if (![source.dataProvider isEqualToString:@"SQL"] ||
      ![source.connectString isEqualToString:@"Data Source=db;Initial Catalog=Sales"])
    XCTFail(@"the source should be as the file had it, not %@ / %@", source.dataProvider, source.connectString);
}

// The pane once edited the report's own field, so undo kept an already-renamed object.
- (void)testUndoOfAFieldRenameInThePanePutsItBack {
  RDLReport *report = [RDLReport emptyReportNamed:@"Sales"];
  RDLDataSet *ds = [[RDLDataSet alloc] init];
  ds.name = @"Rows";
  [ds setFieldNames:@[ @"Sku", @"Amount" ]];
  [report.dataSets addObject:ds];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDatasetFieldsView *pane =
      [[RDLDatasetFieldsView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) context:ctx];
  pane.dataSet = ds;
  [pane reload];
  NSTableView *table = [pane valueForKey:@"table"];
  RDLField *before = [ds.fields firstObject];
  NSString *was = before.name;

  [(id<NSTableViewDataSource>)pane tableView:table
                              setObjectValue:@"Item"
                              forTableColumn:[table tableColumnWithIdentifier:@"name"]
                                         row:0];
  if (![[[ds.fields firstObject] name] isEqualToString:@"Item"])
    XCTFail(@"the pane should rename the field, not leave %@", [[ds.fields firstObject] name]);
  if (![before.name isEqualToString:was])
    XCTFail(@"%@", @"the field the report held should not have been edited behind the editor");

  [ctx.document.undoManager undo];
  if (![[[ds.fields firstObject] name] isEqualToString:was])
    XCTFail(@"one undo should put the name back, not leave %@", [[ds.fields firstObject] name]);
}

// Kept pieces are found by a path naming the dataset.
- (void)testRenamingADatasetCarriesItsKeptPieces {
  NSString *xml =
      @"<?xml version=\"1.0\"?>"
      @"<Report xmlns=\"http://schemas.microsoft.com/sqlserver/reporting/2010/01/reportdefinition\""
      @" xmlns:rd=\"http://schemas.microsoft.com/SQLServer/reporting/reportdesigner\">"
      @"<Width>7.5in</Width>"
      @"<DataSources><DataSource Name=\"Warehouse\"><ConnectionProperties><DataProvider>JSON</DataProvider>"
      @"<ConnectString>jsondata=[]</ConnectString></ConnectionProperties></DataSource></DataSources>"
      @"<DataSets><DataSet Name=\"Sales\"><rd:DataSetInfo><rd:DataSetName>Sales</rd:DataSetName></rd:DataSetInfo>"
      @"<Query><DataSourceName>Warehouse</DataSourceName><CommandText>$[*]</CommandText></Query>"
      @"<Fields><Field Name=\"Amount\"><DataField>Amount</DataField></Field></Fields></DataSet></DataSets>"
      @"<Body><Height>1in</Height><ReportItems/></Body></Report>";
  NSError *err = nil;
  RDLReport *report = [RDLParser reportFromXMLString:xml error:&err];
  if (report == nil || [report.preservedNodes count] == 0) {
    XCTFail(@"the fixture should open with pieces this kit does not read: %@", err.localizedDescription);
    return;
  }
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDataSet *ds = [report.dataSets firstObject];
  [ctx.editor renameDataSet:ds to:@"Ledger"];
  if ([[RDLWriter XMLStringFromReport:report] rangeOfString:@"<rd:DataSetInfo>"].location == NSNotFound)
    XCTFail(@"%@", @"the kept piece should be written under the renamed dataset");

  [ctx.document.undoManager undo];
  if (![ds.name isEqualToString:@"Sales"])
    XCTFail(@"undo should put the name back, not leave %@", ds.name);
  if ([[RDLWriter XMLStringFromReport:report] rangeOfString:@"<rd:DataSetInfo>"].location == NSNotFound)
    XCTFail(@"%@", @"and the kept piece should be written under the name it went back to");
}

// A value missing from a popup showed the first entry, and the next edit wrote it back.
- (void)testTheTextSectionShowsEveryStyleItCanHold {
  RDLReport *report = [RDLReport emptyReportNamed:@"Styled"];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Box";
  box.value = RDLV(@"Total");
  box.style.fontWeight = RDLFontWeightSemiBold;
  box.style.textAlign = RDLTextAlignJustify;
  box.style.verticalAlign = RDLVerticalAlignMiddle;
  box.style.fontStyle = RDLFontStyleItalic;
  box.style.textDecoration = RDLTextDecorationLineThrough;
  box.style.backgroundColor = @"#ffeeaa";
  [report.body.items addObject:box];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.selection selectItem:box inBandWithKey:@"body"];
  RDLInspectorView *inspector =
      [[RDLInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 263, 700) context:ctx];
  [inspector reload];

  NSDictionary<NSString *, NSString *> *shown = @{
    @"weightPop" : RDLStringFromFontWeight(RDLFontWeightSemiBold),
    @"alignPop" : RDLStringFromTextAlign(RDLTextAlignJustify),
    @"verticalPop" : RDLStringFromVerticalAlign(RDLVerticalAlignMiddle),
    @"decorationPop" : RDLStringFromTextDecoration(RDLTextDecorationLineThrough),
  };
  for (NSString *outlet in shown) {
    NSPopUpButton *pop = [inspector valueForKey:outlet];
    if (![[pop titleOfSelectedItem] isEqualToString:shown[outlet]])
      XCTFail(@"%@ shows %@, not %@", outlet, [pop titleOfSelectedItem], shown[outlet]);
  }
  if ([[inspector valueForKey:@"italicCheck"] state] != NSOnState)
    XCTFail(@"%@", @"an italic textbox should show the box ticked");
  NSTextField *background = [inspector valueForKey:@"textBGField"];
  if (![[background stringValue] isEqualToString:@"#ffeeaa"])
    XCTFail(@"the background should be shown, not %@", [background stringValue]);

  NSTextField *format = [inspector valueForKey:@"formatField"];
  [format setStringValue:@"C2"];
  [inspector changed:format];
  if (box.style.fontWeight != RDLFontWeightSemiBold || box.style.textAlign != RDLTextAlignJustify ||
      box.style.verticalAlign != RDLVerticalAlignMiddle ||
      box.style.textDecoration != RDLTextDecorationLineThrough ||
      box.style.fontStyle != RDLFontStyleItalic)
    XCTFail(@"editing the format rewrote the rest: %@ %@ %@ %@",
            RDLStringFromFontWeight(box.style.fontWeight), RDLStringFromTextAlign(box.style.textAlign),
            RDLStringFromVerticalAlign(box.style.verticalAlign),
            RDLStringFromTextDecoration(box.style.textDecoration));
  if (![box.style.format isEqualToString:@"C2"])
    XCTFail(@"%@", @"and the format should have been written");

  [background setStringValue:@"#dfe7ff"];
  [inspector changed:background];
  if (![box.style.backgroundColor isEqualToString:@"#dfe7ff"])
    XCTFail(@"the background should be written, not %@", box.style.backgroundColor);
  [ctx.document.undoManager undo];
  if (![box.style.backgroundColor isEqualToString:@"#ffeeaa"])
    XCTFail(@"%@", @"one undo should put the background back");
}


// Pairing kept pieces by position is right for a rename, but shifts them when a field is removed.
- (void)testRemovingAFieldDoesNotMoveAnothersKeptPieces {
  NSString *xml =
      @"<?xml version=\"1.0\"?>"
      @"<Report xmlns=\"http://schemas.microsoft.com/sqlserver/reporting/2010/01/reportdefinition\""
      @" xmlns:rd=\"http://schemas.microsoft.com/SQLServer/reporting/reportdesigner\">"
      @"<Width>7.5in</Width>"
      @"<DataSources><DataSource Name=\"Warehouse\"><ConnectionProperties><DataProvider>JSON</DataProvider>"
      @"<ConnectString>jsondata=[]</ConnectString></ConnectionProperties></DataSource></DataSources>"
      @"<DataSets><DataSet Name=\"Sales\">"
      @"<Query><DataSourceName>Warehouse</DataSourceName><CommandText>$[*]</CommandText></Query>"
      @"<Fields>"
      @"<Field Name=\"Amount\"><DataField>Amount</DataField>"
      @"<rd:FieldDescription>What it sold for</rd:FieldDescription></Field>"
      @"<Field Name=\"Sku\"><DataField>Sku</DataField>"
      @"<rd:FieldDescription>Stock code</rd:FieldDescription></Field>"
      @"</Fields></DataSet></DataSets>"
      @"<Body><Height>1in</Height><ReportItems/></Body></Report>";
  NSError *err = nil;
  RDLReport *report = [RDLParser reportFromXMLString:xml error:&err];
  RDLDataSet *ds = [report.dataSets firstObject];
  if ([ds.fields count] != 2) {
    XCTFail(@"the fixture should have two fields: %@", err.localizedDescription);
    return;
  }
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx.editor setFields:@[ ds.fields[1] ] ofDataSet:ds];
  NSString *written = [RDLWriter XMLStringFromReport:report];
  if ([written rangeOfString:@"Stock code"].location == NSNotFound)
    XCTFail(@"%@", @"the remaining field should keep what was kept under it");
  if ([written rangeOfString:@"What it sold for"].location != NSNotFound)
    XCTFail(@"%@", @"the removed field's pieces should go with it, not move onto the one left");
}

- (void)testTheDataPaneSaysWhatEachDatasetReads {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLDataView *pane = [[RDLDataView alloc] initWithFrame:NSMakeRect(0, 0, 240, 400) document:ctx.document];
  NSMutableArray<NSString *> *shown = [NSMutableArray array];
  NSMutableArray<NSView *> *pending = [NSMutableArray arrayWithObject:pane];
  while ([pending count]) {
    NSView *view = [pending lastObject];
    [pending removeLastObject];
    [pending addObjectsFromArray:[view subviews]];
    if ([view isKindOfClass:[NSTextField class]] && ![view isHidden])
      [shown addObject:[(NSTextField *)view stringValue]];
  }
  for (NSString *wanted in @[ @"Parameters", @"Data" ])
    if (![shown containsObject:wanted])
      XCTFail(@"the pane should head a section %@; it shows %@", wanted, shown);
  for (RDLDataSet *dataSet in report.dataSets) {
    BOOL found = NO;
    for (NSString *line in shown)
      if ([line hasPrefix:[dataSet.name stringByAppendingString:@"  ·  "]])
        found = YES;
    if (!found)
      XCTFail(@"the pane should have a line for %@: %@", dataSet.name, shown);
  }
  if ([report.dataSets count] == 0)
    XCTFail(@"%@", @"the sample should have a dataset to show");
}

@end
