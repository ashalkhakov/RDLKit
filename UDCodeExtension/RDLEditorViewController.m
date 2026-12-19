/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLEditorViewController.h"
#import <objc/runtime.h>
#import <UDCodeKit/UDCodeDocument.h>
#import <UDPieceTable/UDTextModel.h>
#import "RDLReportDesigner.h"
#import "RDLChecker.h"
#import "RDLTabBadge.h"
#import "RDLTextDiff.h"

static UDDiagnosticSource const RDLIssueSource = @"rdl";
static const CGFloat RDLOutlineWidth = 220;
static const CGFloat RDLOutlineMinimum = 160;

// Keeps its controller next in the responder chain: AppKit does this for view
// controllers, gnustep-gui does not, and reparenting resets it.
@interface RDLEditorView : NSView
@property (nonatomic, weak) IBOutlet NSResponder *controller;
@end

@implementation RDLEditorView

- (void)setNextResponder:(NSResponder *)responder {
  NSResponder *controller = self.controller;
  if (controller == nil || responder == controller) {
    [super setNextResponder:responder];
    return;
  }
  [controller setNextResponder:responder];
  [super setNextResponder:controller];
}

@end

// SF Symbols on macOS; GNUstep has none, so drawn by hand.
static NSImage *RDLInspectorImage(NSString *title) {
  NSDictionary *symbols =
      @{@"Report" : @"ruler", @"Attributes" : @"slider.horizontal.3", @"Style" : @"paintbrush"};
  NSString *symbol = symbols[title];
  if (symbol == nil)
    return nil;
#ifndef GNUSTEP
  if ([NSImage respondsToSelector:@selector(imageWithSystemSymbolName:accessibilityDescription:)])
    return [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:title];
#endif
  NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
  [image lockFocus];
  [[NSColor colorWithCalibratedWhite:0.25 alpha:1] set];
  if ([symbol isEqualToString:@"ruler"]) {
    NSBezierPath *body = [NSBezierPath bezierPathWithRect:NSMakeRect(1.5, 4.5, 13, 7)];
    [body setLineWidth:1.2];
    [body stroke];
    for (NSInteger tick = 0; tick < 5; tick++) {
      CGFloat x = 3.5 + 2.25 * tick;
      [NSBezierPath strokeLineFromPoint:NSMakePoint(x, 11.5)
                                toPoint:NSMakePoint(x, tick % 2 ? 9.5 : 8)];
    }
  } else if ([symbol isEqualToString:@"slider.horizontal.3"]) {
    CGFloat knobs[] = {10.5, 5.5, 8.5};
    for (NSInteger row = 0; row < 3; row++) {
      CGFloat y = 3.5 + 4.5 * row;
      NSBezierPath *track = [NSBezierPath bezierPath];
      [track moveToPoint:NSMakePoint(1.5, y)];
      [track lineToPoint:NSMakePoint(14.5, y)];
      [track setLineWidth:1.2];
      [track setLineCapStyle:NSLineCapStyleRound];
      [track stroke];
      [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(knobs[row] - 1.8, y - 1.8, 3.6, 3.6)] fill];
    }
  } else {
    NSBezierPath *handle = [NSBezierPath bezierPath];
    [handle moveToPoint:NSMakePoint(14, 14)];
    [handle lineToPoint:NSMakePoint(7.5, 7.5)];
    [handle setLineWidth:2];
    [handle setLineCapStyle:NSLineCapStyleRound];
    [handle stroke];
    NSBezierPath *bristles = [NSBezierPath bezierPath];
    [bristles moveToPoint:NSMakePoint(7.5, 8.5)];
    [bristles curveToPoint:NSMakePoint(1.5, 1.5)
             controlPoint1:NSMakePoint(4, 8)
             controlPoint2:NSMakePoint(4.5, 3)];
    [bristles curveToPoint:NSMakePoint(8.5, 7.5)
             controlPoint1:NSMakePoint(5, 2)
             controlPoint2:NSMakePoint(9, 4)];
    [bristles closePath];
    [bristles fill];
  }
  [image unlockFocus];
  return image;
}

@interface RDLEditorViewController () <RDLReportDesignerDelegate, NSSplitViewDelegate>
@property (nonatomic, weak) IBOutlet NSView *problemView;
@property (nonatomic, weak) IBOutlet NSTextField *problemLabel;
@property (nonatomic, weak) IBOutlet NSSplitView *split;
@property (nonatomic, weak) IBOutlet NSView *outlineHost;
@property (nonatomic, weak) IBOutlet NSView *designerHost;
@property (nonatomic, readwrite, strong) RDLReportDesigner *designer;
@property (nonatomic, readwrite, copy) NSString *problem;
@end

// Records nothing (the text's undo is the undo). -removeAllActions re-enables
// registration on both AppKit and GNUstep, so it is turned off again.
@interface RDLNoUndoManager : NSUndoManager
@end

@implementation RDLNoUndoManager

- (instancetype)init {
  if ((self = [super init])) {
    [self setGroupsByEvent:NO];
    [self disableUndoRegistration];
  }
  return self;
}

- (void)removeAllActions {
  [super removeAllActions];
  if ([self isUndoRegistrationEnabled])
    [self disableUndoRegistration];
}

@end

@implementation RDLEditorViewController {
  __weak id<UDWorkbench> _workbench;
  NSUndoManager *_designerUndo;
  BOOL _reading;
  BOOL _writing;
  NSMutableDictionary<NSString *, NSString *> *_issueItems;
}

- (instancetype)initWithDocument:(UDCodeDocument *)document workbench:(id<UDWorkbench>)workbench {
  if ((self = [super initWithNibName:@"RDLEditor"
                              bundle:[NSBundle bundleForClass:[RDLEditorViewController class]]])) {
    _document = document;
    _workbench = workbench;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(textDidChange:)
                                                 name:UDTextModelDidChangeNotification
                                               object:document.textModel];
    [self read];
  }
  return self;
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [NSObject cancelPreviousPerformRequestsWithTarget:self];
}

- (void)loadView {
  [super loadView];
  [_split setPosition:RDLOutlineWidth ofDividerAtIndex:0];
  [self show];
}

#pragma mark Reading

- (NSURL *)baseURL {
  return [_document.fileURL URLByDeletingLastPathComponent];
}

- (RDLReportDesigner *)makeDesigner {
  _designerUndo = [[RDLNoUndoManager alloc] init];
  RDLReportDesigner *designer = [[RDLReportDesigner alloc] initWithReport:nil
                                                              undoManager:_designerUndo];
  designer.delegate = self;
  designer.hosted = YES;
  return designer;
}

- (void)read {
  NSData *data = [[_document.textModel getValue] dataUsingEncoding:NSUTF8StringEncoding];
  if (_designer == nil)
    self.designer = [self makeDesigner];
  NSError *error = nil;
  _reading = YES;
  BOOL read = [_designer loadData:data ?: [NSData data] baseURL:[self baseURL] error:&error];
  _reading = NO;
  self.problem =
      read ? nil
           : [NSString stringWithFormat:@"This is not a report that can be shown: %@",
                                        [error localizedDescription] ?: @"it cannot be read."];
  [self show];
  [self scheduleIssues];
}

// Read at once when visible (an undo); deferred otherwise so typing in a text
// tab does not reparse the whole report per key.
- (void)textDidChange:(NSNotification *)notification {
  (void)notification;
  if (_writing)
    return;
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(readAgain) object:nil];
  if ([self isViewLoaded] && [[self view] window] != nil)
    [self readAgain];
  else
    [self performSelector:@selector(readAgain) withObject:nil afterDelay:0.3];
}

- (void)readAgain {
  NSString *selected = [_designer selectedItemName];
  [self read];
  if (selected != nil && self.problem == nil)
    [_designer selectItemNamed:selected];
}

#pragma mark Writing

// Deferred so one user action (several designer changes) is one text edit and one undo.
- (void)reportDesignerDidChange:(RDLReportDesigner *)designer {
  (void)designer;
  if (_reading)
    return;
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(write) object:nil];
  [self performSelector:@selector(write) withObject:nil afterDelay:0];
  [_workbench closeLibrary];
}

// Line-run edits applied together: undone as one, and the file's diff stays minimal.
- (void)write {
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(write) object:nil];
  if (_designer == nil || self.problem != nil)
    return;
  NSString *text = [_designer RDLString];
  UDTextModel *model = _document.textModel;
  NSString *old = [model getValue];
  // Drop a byte order mark the original text did not have.
  if ([text hasPrefix:@"﻿"] && ![old hasPrefix:@"﻿"])
    text = [text substringFromIndex:1];
  if (text == nil || [text isEqualToString:old])
    return;
  NSMutableArray *edits = [NSMutableArray array];
  for (RDLTextChange *change in RDLLineChanges(old, text)) {
    UDPosition from = [model getPositionAt:(NSInteger)change.offset];
    UDPosition to = [model getPositionAt:(NSInteger)(change.offset + change.length)];
    UDRange range = {from.line, from.column, to.line, to.column};
    [edits addObject:[[UDTextModelEdit alloc] initWithRange:range text:change.text]];
  }
  _writing = YES;
  [model applyEdits:edits];
  _writing = NO;
// The designer opens an undo group per action even with nothing recorded.
  [_designerUndo removeAllActions];
  [self scheduleIssues];
}

#pragma mark Showing

- (void)show {
  if (![self isViewLoaded])
    return;
  NSView *editor = [_designer view];
  NSView *outline = _designer.navigatorPane;
  if (self.problem == nil && editor != nil) {
    if ([editor superview] != _designerHost) {
      [editor setFrame:[_designerHost bounds]];
      [editor setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
      [_designerHost addSubview:editor];
      if ([editor nextResponder] != _designer) {
        [_designer setNextResponder:[editor nextResponder]];
        [editor setNextResponder:_designer];
      }
    }
    if (outline != nil && [outline superview] != _outlineHost) {
      [outline setFrame:[_outlineHost bounds]];
      [outline setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
      [_outlineHost addSubview:outline];
    }
    [_split setHidden:NO];
    [self.problemView setHidden:YES];
  } else {
    [_split setHidden:YES];
    [self.problemLabel setStringValue:self.problem ?: @""];
    [self.problemView setHidden:NO];
  }
}

- (BOOL)splitView:(NSSplitView *)splitView shouldAdjustSizeOfSubview:(NSView *)subview {
  (void)splitView;
  return subview != _outlineHost;
}

- (CGFloat)splitView:(NSSplitView *)splitView
    constrainMinCoordinate:(CGFloat)proposed
               ofSubviewAt:(NSInteger)index {
  (void)splitView;
  (void)index;
  return MAX(proposed, RDLOutlineMinimum);
}

#pragma mark Issues

- (void)scheduleIssues {
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(findIssues) object:nil];
  [self performSelector:@selector(findIssues) withObject:nil afterDelay:0.5];
}

- (void)findIssues {
  NSMutableArray *items = [NSMutableArray array];
  _issueItems = [NSMutableDictionary dictionary];
  if (_designer != nil && self.problem == nil) {
    NSString *text = [_document.textModel getValue];
    for (RDLDiagnostic *problem in [RDLChecker checkReport:_designer.report]) {
      NSInteger line = 1;
      if (problem.itemName != nil) {
        NSRange at = [text rangeOfString:[NSString stringWithFormat:@"Name=\"%@\"", problem.itemName]];
        if (at.location != NSNotFound)
          line = [_document.textModel getPositionAt:(NSInteger)at.location].line;
      }
      UDDiagnosticSeverity severity = problem.severity == RDLDiagnosticSeverityError
                                          ? UDDiagnosticSeverityError
                                          : UDDiagnosticSeverityWarning;
      NSString *message = [problem.path length] > 0
                              ? [NSString stringWithFormat:@"%@: %@", problem.path, problem.message]
                              : problem.message;
      [items addObject:[[UDDiagnosticItem alloc] initWithLine:line
                                                       column:0
                                                      message:message
                                                     severity:severity
                                                       source:RDLIssueSource]];
      if (problem.itemName != nil)
        _issueItems[[NSString stringWithFormat:@"%ld %@", (long)line, message]] = problem.itemName;
    }
  }
  [_document.diagnosticStore setDiagnostics:items forSource:RDLIssueSource];
}

#pragma mark The window's panes (UDEditorPanes)

- (NSArray<NSViewController *> *)inspectorViewControllers {
  return _designer.inspectorControllers ?: @[];
}

- (NSImage *)imageForInspectorViewController:(NSViewController *)viewController {
  return RDLInspectorImage(viewController.title);
}

- (NSArray<NSViewController *> *)bottomAreaViewControllers {
  NSViewController *groups = _designer.groupsController;
  return groups != nil ? @[ groups ] : @[];
}

- (NSImage *)imageForBottomAreaViewController:(NSViewController *)viewController {
  if (viewController != _designer.groupsController)
    return nil;
  NSImage *image = RDLTabBadge(@"G", 0.36, 0.49, 0.72);
  [image setSize:NSMakeSize(16, 16)];
  return image;
}

- (NSViewController *)libraryViewController {
  return _designer.insertController;
}

- (void)revealDiagnostic:(UDDiagnosticItem *)diagnostic {
  NSString *item = _issueItems[[NSString stringWithFormat:@"%ld %@", (long)diagnostic.line,
                                                          diagnostic.message]];
  if (item != nil)
    [_designer selectItemNamed:item];
}

- (id)fieldEditorForClient:(id)client {
  return [_designer fieldEditorForClient:client];
}

#pragma mark The designer (RDLReportDesignerDelegate)

// Don't steal focus from the Style inspector, which shows the selection too.
- (void)reportDesigner:(RDLReportDesigner *)designer showPart:(NSViewController *)part {
  NSArray *inspectors = designer.inspectorControllers;
  if ([inspectors indexOfObjectIdenticalTo:part] != NSNotFound) {
    if ([inspectors count] > 2 && [[inspectors[2] view] window] != nil)
      return;
    [_workbench showEditorInspector:part];
  } else {
    [_workbench showEditorBottomPane:part];
  }
}

- (BOOL)reportDesigner:(RDLReportDesigner *)designer openSubreportAtURL:(NSURL *)url {
  (void)designer;
  [_workbench showURL:url];
  return YES;
}

#pragma mark Actions

// Forwarded so commands work from the Document Outline, outside the designer's view.
- (BOOL)isDesignerCommand:(SEL)action {
  for (RDLReportDesignerCommand *command in [RDLReportDesigner commands])
    if (sel_isEqual(command.action, action))
      return YES;
  return NO;
}

- (BOOL)respondsToSelector:(SEL)selector {
  if ([super respondsToSelector:selector])
    return YES;
  return [self isDesignerCommand:selector] && [[_designer view] respondsToSelector:selector];
}

- (id)forwardingTargetForSelector:(SEL)selector {
  if ([self isDesignerCommand:selector] && [[_designer view] respondsToSelector:selector])
    return [_designer view];
  return [super forwardingTargetForSelector:selector];
}

- (IBAction)undo:(id)sender {
  (void)sender;
  [self write];
  [_document.textModel.undoManager undo];
}

- (IBAction)redo:(id)sender {
  (void)sender;
  [_document.textModel.undoManager redo];
}

- (IBAction)showAsText:(id)sender {
  (void)sender;
  [_workbench showDocumentAsText:_document];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
  SEL action = [item action];
  if (sel_isEqual(action, @selector(undo:)))
    return _document.textModel.undoManager.canUndo;
  if (sel_isEqual(action, @selector(redo:)))
    return _document.textModel.undoManager.canRedo;
  if ([self isDesignerCommand:action])
    return [_designer validateUserInterfaceItem:item];
  return YES;
}

@end
