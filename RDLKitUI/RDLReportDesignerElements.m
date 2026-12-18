/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReportDesigner.h"
#import "RDLReportDesignerInternal.h"
#import "RDLKitUIBundle.h"
#import "RDLChange.h"
#import "RDLSelection.h"
#import "RDLPreviewWindow.h"
#import "RDLGroupsView.h"
#import "RDLSourceView.h"
#import "RDLCanvasView.h"
#import "RDLEditingContext.h"
#import "RDLInspectorView.h"
#import "RDLDataView.h"
#import "RDLExpressionHelper.h"
#import "RDLOutlineDataSource.h"
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLSamples.h"
#import "RDLCompatibility.h"
#import "RDLTabBadge.h"
#import "RDLDatasetNavigator.h"
#import "RDLDataSourceNavigator.h"
#import "RDLParameterInspectorView.h"
#import "RDLProblemsView.h"
#import "RDLParameterNavigator.h"
#import "RDLDataSourceView.h"
#import "RDLDatasetFieldsView.h"
#import "RDLInsertPalette.h"
#import "RDLPane.h"
#import "RDLFieldInspectorView.h"
#import "RDLPageGeometry.h"
#import "ThirdParty/DMTabBar/DMTabBar.h"
#import "ThirdParty/DMTabBar/DMTabBarItem.h"
#import <objc/runtime.h>
#import "RDLReportDesignerParts.h"

// The delegate methods the class says it answers are answered here.
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLReportDesigner (RDLElements)

#pragma mark - Subreports

- (NSURL *)URLForSubreport:(RDLSubreport *)subreport {
  // Against the report's own file, or -- for a sample, which opens untitled --
  // the folder it was read from. Both are "beside the report that names it",
  // which is what MS-RDL resolves against.
  NSURL *base = [self.context.document baseURL];
  if (base == nil || [subreport.reportName length] == 0)
    return nil;
  RDLSubreportLoader *loader = [[RDLSubreportLoader alloc] initWithBaseURL:base];
  return [loader URLForReportName:subreport.reportName];
}

// A subreport is another .rdl. Opening one is opening that document -- its own
// window, its own undo stack, its own save -- placed beside this one so the
// master and the detail can be seen together, which is the whole reason to
// have two windows rather than an editor inside an editor.
- (void)editSubreport:(id)sender {
  (void)sender;
  RDLItem *item = [self.context selectedItem];
  if (![item isKindOfClass:[RDLSubreport class]])
    return;
  RDLSubreport *sub = (RDLSubreport *)item;
  if ([sub.reportName length] == 0) {
    [self complain:@"This subreport does not name a report yet"
              detail:@"Type the name of a report file beside this one — \"Crates\" for "
                     @"Crates.rdl — and try again."];
    return;
  }
  // Resolution needs a folder to be relative to: the report's own file, or the
  // one a sample was read from.
  NSURL *url = [self URLForSubreport:sub];
  if (url == nil) {
    [self complain:@"Save this report first"
              detail:@"A subreport is named relative to the report that shows it, so this "
                     @"report needs a file of its own before the other one can be found."];
    return;
  }
  if (![[NSFileManager defaultManager] fileExistsAtPath:[url path]]) {
    // Creating one needs somewhere to put it, and that is this report's own
    // folder -- not the folder a sample was read out of, which is inside the
    // application.
    if (self.context.document.fileURL == nil) {
      [self complain:@"Save this report first"
                detail:[NSString stringWithFormat:@"There is no report called \"%@\" beside this "
                                                  @"one yet, and this report has no file of its "
                                                  @"own to put one next to.", sub.reportName]];
      return;
    }
    if (![self offerToCreateSubreportAt:url named:sub.reportName])
      return;
  }
  [self openSubreportAtURL:url];
}

// The host opens it, however it opens files; a designer whose host does not
// say opens it in a designer window of its own.
- (void)openSubreportAtURL:(NSURL *)url {
  id<RDLReportDesignerDelegate> delegate = self.delegate;
  if ([delegate respondsToSelector:@selector(reportDesigner:openSubreportAtURL:)] &&
      [delegate reportDesigner:self openSubreportAtURL:url])
    return;
  NSError *err = nil;
  if (![RDLReportDesignerWindowController showDesignerForURL:url error:&err])
    [self complain:@"Could not open the subreport" detail:err.localizedDescription ?: @""];
}

// A subreport that has been named but not written yet. Offering to make it is
// the difference between naming one and having one: the alternative is leaving
// the designer and creating an empty file by hand.
- (BOOL)offerToCreateSubreportAt:(NSURL *)url named:(NSString *)name {
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:[NSString stringWithFormat:@"There is no report called \"%@\" here yet",
                                                   name]];
  [alert setInformativeText:[NSString stringWithFormat:@"Create %@ beside this report?",
                                                       [url lastPathComponent]]];
  [alert addButtonWithTitle:@"Create"];
  [alert addButtonWithTitle:@"Cancel"];
  if ([alert runModal] != NSAlertFirstButtonReturn)
    return NO;
  RDLReport *blank = [RDLSamples blankReport];
  blank.name = [[url lastPathComponent] stringByDeletingPathExtension];
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:blank];
  NSError *err = nil;
  if (![doc saveToURL:url error:&err]) {
    [self complain:@"Could not create the subreport" detail:err.localizedDescription ?: @""];
    return NO;
  }
  return YES;
}

- (void)complain:(NSString *)message detail:(NSString *)detail {
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:message];
  [alert setInformativeText:detail ?: @""];
  [alert runModal];
}

#pragma mark - Add / remove elements

// The panel frame, its caption and its Cancel button are in
// RDLAddElementPanel.xib; only the one button per allowed element kind, and
// the height needed to hold them, depend on the selection.
- (void)addElement:(id)sender {
  (void)sender;
  NSArray *kinds = [self.context allowedElementKinds];
  if (![self loadAddElementPanel])
    return;
  [self.paletteCancelButton setTag:0];
  [self.paletteInfoLabel setStringValue:[NSString stringWithFormat:@"Insert %@",
                                                               [self.context insertionDescription]]];
  [self layOutAddElementPanelForKinds:kinds];
  [self.palettePanel center];
  NSInteger code = [NSApp runModalForWindow:self.palettePanel];
  [self.palettePanel orderOut:nil];
  // Kept, not dropped here. The modal session has only just ended and the
  // window is still on its way out of the event loop and the theme, so
  // releasing it inside the same turn hands back memory something else is
  // still holding -- which on GNUstep is an abort in the allocator rather
  // than anything that names this line. The next -addElement: loads the nib
  // again and the outlet's old panel goes then, well clear of all that.
  if (code >= 1 && code <= (NSInteger)[kinds count])
    [self.context addItemOfKind:(RDLItemKind)[kinds[(NSUInteger)(code - 1)] integerValue]];
}

// The panel itself, from its XIB. Its own method because a check needs the
// panel without the modal session that -addElement: runs, and because the nib
// has to be looked for in the bundle this class was loaded from.
- (BOOL)loadAddElementPanel {
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLAddElementPanel"
                                        bundle:RDLKitUIBundle()];
  if (![nib instantiateWithOwner:self topLevelObjects:NULL])
    return NO;
  RDLOwnWindow(self.palettePanel);
  return YES;
}

// The panel is one button per allowed kind, between the caption and Cancel, so
// its height depends on how many kinds there are. Everything is placed here
// rather than left to the XIB's springs: the caption and the Cancel button
// have to move with the window, and a panel that grows by seven rows while its
// caption stays where it was is a panel whose first buttons are underneath it.
//
// Published so the arithmetic can be checked without a modal session -- which
// is the only way to check it at all, since the panel runs one.
- (void)layOutAddElementPanelForKinds:(NSArray<NSNumber *> *)kinds {
  const CGFloat margin = 12, captionHeight = 20, buttonHeight = 26, gap = 4, width = 260;
  NSUInteger count = [kinds count];
  CGFloat buttons = count ? count * buttonHeight + (count - 1) * gap : 0;
  CGFloat height = margin + captionHeight + gap + buttons + margin + buttonHeight + margin;
  [self.palettePanel setContentSize:NSMakeSize(width, height)];
  NSView *content = [self.palettePanel contentView];

  // Anything left over from the last time this panel was laid out: the nib is
  // instantiated afresh each time, but a check may drive this twice.
  for (NSView *view in [[content subviews] copy])
    if (view != self.paletteInfoLabel && view != self.paletteCancelButton && view != self.paletteKindButtonPrototype)
      [view removeFromSuperview];

  [self.paletteInfoLabel setFrame:NSMakeRect(14, height - margin - captionHeight, width - 28,
                                         captionHeight)];
  [self.paletteCancelButton setFrame:NSMakeRect(14, margin, width - 28, buttonHeight)];

  CGFloat y = height - margin - captionHeight - gap - buttonHeight;
  NSInteger tag = 1;
  for (NSNumber *kind in kinds) {
    NSButton *b = RDLCopyOfPrototype(self.paletteKindButtonPrototype);
    [b setFrame:NSMakeRect(14, y, width - 28, buttonHeight)];
    [b setTitle:RDLTitleOfItemKind((RDLItemKind)[kind integerValue])];
    [b setTag:tag];
    [content addSubview:b];
    y -= buttonHeight + gap;
    tag += 1;
  }
}

- (void)paletteChoose:(NSButton *)sender {
  [NSApp stopModalWithCode:[sender tag]];
}

- (void)removeElement:(id)sender {
  (void)sender;
  [self.context deleteSelectedItem];
}

@end
