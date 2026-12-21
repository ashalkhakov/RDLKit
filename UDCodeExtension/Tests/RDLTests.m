/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Tests of UDCode's RDL extension against UDCode's document and text model.
#import <XCTest/XCTest.h>
#import <objc/runtime.h>
#import <UDCodeKit/UDCodeDocument.h>
#import <UDCodeKit/UDCommands.h>
#import <UDPieceTable/UDTextModel.h>
#import "RDLEditorViewController.h"
#import "RDLExtension.h"
#import "RDLTextDiff.h"
#import "RDLReportDesigner.h"
#import "RDLKit.h"
#import "RDLSamples.h"

@interface RDLTestWorkbench : NSObject
@property (nonatomic, strong) NSMutableArray<NSViewController *> *inspectors, *bottomPanes;
@property (nonatomic, strong) NSMutableArray<NSURL *> *opened;
@property (nonatomic, strong) NSMutableArray<NSArray<NSString *> *> *untitled;
@property (nonatomic, assign) NSUInteger librariesClosed;
@end

@implementation RDLTestWorkbench
- (instancetype)init {
  if ((self = [super init])) {
    _inspectors = [NSMutableArray array];
    _bottomPanes = [NSMutableArray array];
    _opened = [NSMutableArray array];
  }
  return self;
}
- (BOOL)showEditorInspector:(NSViewController *)inspector {
  [_inspectors addObject:inspector];
  return YES;
}
- (BOOL)showEditorBottomPane:(NSViewController *)pane {
  [_bottomPanes addObject:pane];
  return YES;
}
- (void)closeLibrary {
  _librariesClosed++;
}
- (void)showURL:(NSURL *)url {
  [_opened addObject:url];
}
- (void)openUntitledDocumentWithText:(NSString *)text languageMode:(NSString *)identifier {
  if (!_untitled) _untitled = [NSMutableArray array];
  [_untitled addObject:@[ text, identifier ]];
}
@end

@interface RDLTests : XCTestCase
@end

@implementation RDLTests {
  UDCodeDocument *_document;
  RDLEditorViewController *_tab;
  RDLTestWorkbench *_workbench;
  NSWindow *_window;
  NSUInteger _edits;
}

- (void)setUp {
  [super setUp];
  [NSApplication sharedApplication];
}

- (void)tearDown {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [_window orderOut:nil];
  [super tearDown];
}

- (NSString *)stockReport {
  NSString *here = [[NSString stringWithUTF8String:__FILE__] stringByDeletingLastPathComponent];
  // gnustep-make compiles from the bundle's directory, making __FILE__ relative.
  if (![here isAbsolutePath])
    here = [[[NSFileManager defaultManager] currentDirectoryPath] stringByAppendingPathComponent:here];
  NSString *path = [[[here stringByDeletingLastPathComponent] stringByDeletingLastPathComponent]
      stringByAppendingPathComponent:@"Examples/ReportHost/Stock.rdl"];
  return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
}

- (void)countEdit:(NSNotification *)notification {
  (void)notification;
  _edits++;
}

- (void)spin:(NSTimeInterval)seconds {
  [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

// Up to five seconds: a loaded machine is slow to write and re-read.
- (void)waitFor:(BOOL (^)(void))condition {
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
  while (!condition() && [until timeIntervalSinceNow] > 0)
    [self spin:0.02];
}

- (NSUInteger)textboxesIn:(NSString *)text {
  return [[text componentsSeparatedByString:@"<Textbox "] count] - 1;
}

- (void)openText:(NSString *)text {
  _document = [[UDCodeDocument alloc] initWithText:text fileURL:nil languageMode:nil];
  _workbench = [[RDLTestWorkbench alloc] init];
  _tab = [[RDLEditorViewController alloc] initWithDocument:_document
                                                 workbench:(id<UDWorkbench>)_workbench];
  _window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1100, 700)
                                        styleMask:NSWindowStyleMaskTitled
                                          backing:NSBackingStoreBuffered
                                            defer:YES];
  [_window setReleasedWhenClosed:NO];
  [[_tab view] setFrame:[[_window contentView] bounds]];
  [[_window contentView] addSubview:[_tab view]];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(countEdit:)
                                               name:UDTextModelDidChangeNotification
                                             object:_document.textModel];
}

- (void)testAReportOpensInTheDesigner {
  NSString *text = [self stockReport];
  XCTAssertNotNil(text);
  [self openText:text];
  XCTAssertNil(_tab.problem);
  XCTAssertTrue(_tab.designer.isHosted);
  XCTAssertNotNil([_tab.designer.report itemNamed:@"Total" inBand:NULL]);
  XCTAssertTrue([[_tab.designer view] isDescendantOf:[_tab view]]);
  XCTAssertTrue([_tab.designer.navigatorPane isDescendantOf:[_tab view]],
                @"the Document Outline is the tab's");
  [self spin:0.1];
  XCTAssertEqualObjects([_document.textModel getValue], text);
  XCTAssertEqual(_edits, (NSUInteger)0);
}

- (void)testAChangeIsOneEditOfTheTextAndItsUndoReadsTheReportAgain {
  NSString *text = [self stockReport];
  [self openText:text];
  XCTAssertTrue([_tab.designer selectItemNamed:@"Total"]);
  XCTAssertTrue([_tab.designer performCommand:NSSelectorFromString(@"duplicate:")]);
  [self waitFor:^BOOL { return self->_edits >= 1; }];
  XCTAssertEqual(_edits, (NSUInteger)1, @"one action, one edit");
  NSString *changed = [_document.textModel getValue];
  XCTAssertEqual([self textboxesIn:changed], (NSUInteger)4);
  XCTAssertEqualObjects(changed, [_tab.designer RDLString]);
  XCTAssertFalse([_tab.designer.undoManager canUndo], @"the designer records no undo of its own");
  XCTAssertTrue(_document.textModel.undoManager.canUndo);

  // Duplicate selected the copy, which the undo removes.
  XCTAssertTrue([_tab.designer selectItemNamed:@"Total"]);
  [_tab undo:nil];
  XCTAssertEqualObjects([_document.textModel getValue], text);
  [self waitFor:^BOOL { return [self textboxesIn:[self->_tab.designer RDLString]] == 3; }];
  XCTAssertEqual([self textboxesIn:[_tab.designer RDLString]], (NSUInteger)3);
  XCTAssertEqualObjects([_tab.designer selectedItemName], @"Total", @"still selected");

  [_tab redo:nil];
  [self waitFor:^BOOL { return [self textboxesIn:[self->_tab.designer RDLString]] == 4; }];
  XCTAssertEqualObjects([_document.textModel getValue], changed);
  XCTAssertEqual([self textboxesIn:[_tab.designer RDLString]], (NSUInteger)4);
}

// Emptying an undo manager re-enables registration; the designer's must stay off.
- (void)testTheDesignerRecordsNoUndoAfterAReadOrAWrite {
  [self openText:[self stockReport]];
  XCTAssertFalse([_tab.designer.undoManager isUndoRegistrationEnabled],
                 @"the designer's read, which empties its undo, must not turn its recording on");
  XCTAssertTrue([_tab.designer selectItemNamed:@"Total"]);
  XCTAssertTrue([_tab.designer performCommand:NSSelectorFromString(@"duplicate:")]);
  [self waitFor:^BOOL { return self->_edits >= 1; }];
  XCTAssertEqual(_edits, (NSUInteger)1);
  XCTAssertFalse([_tab.designer.undoManager isUndoRegistrationEnabled],
                 @"emptying the designer's undo must not turn its recording on");
  XCTAssertTrue([_tab.designer selectItemNamed:@"Total"]);
  XCTAssertTrue([_tab.designer performCommand:NSSelectorFromString(@"duplicate:")]);
  [self waitFor:^BOOL { return self->_edits >= 2; }];
  XCTAssertEqual(_edits, (NSUInteger)2, @"the second action, the second edit");
  XCTAssertEqual([self textboxesIn:[_document.textModel getValue]], (NSUInteger)5);
  XCTAssertFalse([_tab.designer.undoManager canUndo], @"the designer records no undo of its own");
}

- (void)testTheEditIsTheLinesThatChanged {
  [self openText:[self stockReport]];
  // The first change normalises the file as RDLKit writes it; the second is measured.
  XCTAssertTrue([_tab.designer selectItemNamed:@"Title"]);
  XCTAssertTrue([_tab.designer performCommand:NSSelectorFromString(@"duplicate:")]);
  [self waitFor:^BOOL { return self->_edits >= 1; }];
  NSString *text = [_document.textModel getValue];
  __block UDTextModelContentChange *change = nil;
  id observer = [[NSNotificationCenter defaultCenter]
      addObserverForName:UDTextModelDidChangeNotification
                  object:_document.textModel
                   queue:nil
              usingBlock:^(NSNotification *note) {
                change = [[[note userInfo] objectForKey:UDTextModelChangesKey] firstObject];
              }];
  XCTAssertTrue([_tab.designer selectItemNamed:@"Total"]);
  XCTAssertTrue([_tab.designer performCommand:@selector(delete:)]);
  [self waitFor:^BOOL { return change != nil; }];
  [[NSNotificationCenter defaultCenter] removeObserver:observer];
  XCTAssertNotNil(change);
  XCTAssertEqual(change.range.startColumn, (NSInteger)1);
  XCTAssertLessThan(change.rangeLength, (NSInteger)[text length] / 3);
  XCTAssertTrue([[_document.textModel getValue] rangeOfString:@"Name=\"Total\""].location ==
                NSNotFound);
}

// Applied last first: offsets are old's.
static NSString *RDLApplied(NSString *old, NSArray<RDLTextChange *> *changes) {
  NSMutableString *text = [old mutableCopy];
  for (RDLTextChange *change in [changes reverseObjectEnumerator])
    [text replaceCharactersInRange:NSMakeRange(change.offset, change.length) withString:change.text];
  return text;
}

- (void)testTheLineDiffChangesOnlyWhatDiffers {
  NSString *old = @"a\r\nb\r\nc\r\nd\r\ne\r\nf\r\ng\r\n";
  XCTAssertEqual([RDLLineChanges(old, old) count], (NSUInteger)0);
  NSString *new = @"a\r\nB\r\nc\r\nd\r\ne\r\nx\r\nf\r\ng\r\n";
  NSArray *changes = RDLLineChanges(old, new);
  XCTAssertEqual([changes count], (NSUInteger)2);
  RDLTextChange *first = [changes firstObject], *last = [changes lastObject];
  XCTAssertEqual(first.offset, (NSUInteger)3);
  XCTAssertEqualObjects(first.text, @"B\r\n");
  XCTAssertEqual(last.length, (NSUInteger)0);
  XCTAssertEqualObjects(last.text, @"x\r\n");
  XCTAssertEqualObjects(RDLApplied(old, changes), new);
  for (NSString *other in @[ @"c\r\nd\r\ne\r\nf\r\ng\r\n", @"a\r\nb\r\nc", @"", @"z",
                             @"a\r\nb\r\nc\r\nd\r\ne\r\nf\r\ng\r\nh" ]) {
    XCTAssertEqualObjects(RDLApplied(old, RDLLineChanges(old, other)), other);
    XCTAssertEqualObjects(RDLApplied(other, RDLLineChanges(other, old)), old);
  }
}

- (void)testATextThatIsNoReportSaysWhy {
  [self openText:@"this is not RDL"];
  XCTAssertNotNil(_tab.problem);
  XCTAssertFalse([[_tab valueForKey:@"problemView"] isHidden]);
  UDTextModel *model = _document.textModel;
  UDRange all = [model validateRange:(UDRange){1, 1, NSIntegerMax, NSIntegerMax}];
  [model applyEdits:@[ [[UDTextModelEdit alloc] initWithRange:all text:[self stockReport]] ]];
  [self waitFor:^BOOL { return self->_tab.problem == nil; }];
  XCTAssertNil(_tab.problem);
  XCTAssertTrue([[_tab valueForKey:@"problemView"] isHidden]);
  XCTAssertNotNil([_tab.designer.report itemNamed:@"Title" inBand:NULL]);
}

- (void)testItsPartsAreTheWindowsPanes {
  [self openText:[self stockReport]];
  NSArray *inspectors = [_tab inspectorViewControllers];
  NSArray *expected = @[ @"Report", @"Attributes", @"Style" ];
  XCTAssertEqualObjects([inspectors valueForKey:@"title"], expected);
  for (NSViewController *inspector in inspectors) {
    XCTAssertNotNil([_tab imageForInspectorViewController:inspector], @"%@", inspector.title);
    XCTAssertFalse([[inspector view] isDescendantOf:[_tab view]], @"not in the tab");
  }
  NSArray *panes = [_tab bottomAreaViewControllers];
  XCTAssertEqualObjects([panes valueForKey:@"title"], @[ @"Groups" ]);
  XCTAssertNotNil([_tab imageForBottomAreaViewController:[panes firstObject]]);
  XCTAssertEqual([_tab libraryViewController], _tab.designer.insertController);
  XCTAssertNotNil([_tab libraryViewController]);

  XCTAssertTrue([_tab.designer selectItemNamed:@"Title"]);
  XCTAssertEqual([_workbench.inspectors lastObject], inspectors[1]);
  [_tab.designer toggleGroupsPane:nil];
  XCTAssertEqual([_workbench.bottomPanes lastObject], [panes firstObject]);

  NSTextField *outside = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
  XCTAssertNil([_tab fieldEditorForClient:outside]);
}

- (void)testItsProblemsAreTheDocumentsDiagnostics {
  NSString *text = [[self stockReport] stringByReplacingOccurrencesOfString:@"Fields!Qty.Value, \"Items\""
                                                                 withString:@"Fields!NoSuchField.Value, \"Items\""];
  [self openText:text];
  UDDiagnosticItem *wrong = nil;
  for (NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5]; wrong == nil && [until timeIntervalSinceNow] > 0;) {
    [self spin:0.1];
    for (UDDiagnosticItem *item in _document.diagnosticStore.allDiagnostics)
      if ([item.message rangeOfString:@"NoSuchField"].location != NSNotFound)
        wrong = item;
  }
  XCTAssertNotNil(wrong, @"%@", [_document.diagnosticStore.allDiagnostics valueForKey:@"message"]);
  NSString *line = [_document.textModel getLineContent:wrong.line];
  XCTAssertTrue([line rangeOfString:@"Name=\"Total\""].location != NSNotFound,
                @"at its item's line: %@", line);
  XCTAssertTrue([_tab.designer selectItemNamed:@"Title"]);
  [_tab revealDiagnostic:wrong];
  XCTAssertEqualObjects([_tab.designer selectedItemName], @"Total");
}

- (void)testTheTabIsInTheChainAndTheMenusAreAnswered {
  [self openText:[self stockReport]];
  NSView *outline = [_tab.designer valueForKey:@"outline"];
  BOOL tab = NO;
  for (NSResponder *responder = outline; responder != nil; responder = [responder nextResponder])
    tab = tab || responder == _tab;
  XCTAssertTrue(tab, @"the tab is after the Document Outline");

  NSArray *items = [[[RDLExtension alloc] init] editorMenuItemsForWorkbench:nil];
  NSArray *titles = [items valueForKey:@"title"];
  NSArray *expected = @[ @"Report", @"Arrange", @"Canvas" ];
  XCTAssertEqualObjects(titles, expected);
  NSMutableSet *commands = [NSMutableSet set];
  for (RDLReportDesignerCommand *command in [RDLReportDesigner commands])
    [commands addObject:NSStringFromSelector(command.action)];
  for (NSMenuItem *menu in items)
    for (NSMenuItem *item in [[menu submenu] itemArray]) {
      if ([item isSeparatorItem])
        continue;
      XCTAssertTrue([commands containsObject:NSStringFromSelector([item action])], @"%@",
                    [item title]);
    }
  XCTAssertTrue([_tab.designer selectItemNamed:@"Total"]);
  XCTAssertTrue([_tab respondsToSelector:@selector(delete:)]);
  [_tab performSelector:@selector(delete:) withObject:nil];
  [self waitFor:^BOOL {
    return [[self->_document.textModel getValue] rangeOfString:@"Name=\"Total\""].location == NSNotFound;
  }];
  XCTAssertTrue([[_document.textModel getValue] rangeOfString:@"Name=\"Total\""].location ==
                NSNotFound);
}

// File › New › File from Template…'s Report: its command in the file/newFile
// menu (LanguageInfo.plist), registered as the extension loads; run, a blank
// report, untitled, in the window.
- (void)testNewReportIsInFileNewsMenu {
  NSString *path = [[NSBundle bundleForClass:[RDLExtension class]] pathForResource:@"LanguageInfo" ofType:@"plist"];
  NSDictionary *contributes = [NSDictionary dictionaryWithContentsOfFile:path][@"contributes"];
  XCTAssertNotNil(contributes, @"%@", path);
  UDCommandRegistry *commands = [[UDCommandRegistry alloc] init];
  [commands addContributions:contributes source:@"RDL"];
  NSArray<UDMenuEntry *> *entries = [commands entriesOfMenu:UDMenuNewFile];
  XCTAssertEqualObjects([entries valueForKey:@"command"], @[ RDLNewReportCommand ]);
  XCTAssertEqualObjects([entries valueForKey:@"title"], @[ @"Report" ]);
  XCTAssertEqualObjects([entries valueForKey:@"group"], @[ @"RDL" ]);

  [[[RDLExtension alloc] init] extensionDidLoad:[NSBundle bundleForClass:[RDLExtension class]]];
  RDLTestWorkbench *workbench = [[RDLTestWorkbench alloc] init];
  [[UDCommandRegistry sharedRegistry] executeCommand:RDLNewReportCommand workbench:(id<UDWorkbench>)workbench arguments:@[]];
  XCTAssertEqual(workbench.untitled.count, 1u);
  XCTAssertEqualObjects(workbench.untitled.firstObject.lastObject, @"rdl");
  NSError *error = nil;
  RDLReport *report = [RDLParser reportFromXMLString:workbench.untitled.firstObject.firstObject error:&error];
  XCTAssertNotNil(report, @"%@", error);
  XCTAssertEqualObjects(workbench.untitled.firstObject.firstObject, [RDLWriter XMLStringFromReport:[RDLSamples blankReport]]);
}

@end
