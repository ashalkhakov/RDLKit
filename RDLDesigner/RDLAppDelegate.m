#import "RDLAppDelegate.h"
#import "RDLDesignerWindow.h"
#import "RDLDocument.h"
#import "RDLGeneratorWindow.h"
#import "RDLWelcomeWindow.h"
#import "RDLEditingContext.h"
#import "RDLNewReportPanel.h"
#import "RDLSamples.h"
#import "RDLUpdater.h"
#import <objc/runtime.h>

// Check for Updates…'s tag in MainMenu.xib, removed where there is no updater.
static const NSInteger RDLCheckForUpdatesTag = 1001;

@implementation RDLAppDelegate {
  RDLUpdater *_updater;
}

// Sparkle wants this before launch finishes; XCTest has no network.
- (void)applicationWillFinishLaunching:(NSNotification *)n {
  (void)n;
  BOOL testing = [[NSProcessInfo processInfo] environment][@"XCTestConfigurationFilePath"] != nil;
  _updater = [[RDLUpdater alloc] initStarting:!testing];
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
  (void)n;
  [self loadMenuBar];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(newReportThenDesigner:)
                                               name:RDLOpenDesignerNotification
                                             object:nil];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(showGenerator:)
                                               name:RDLOpenGeneratorNotification
                                             object:nil];
  [self showLibrary:nil];
}

// The library opens at launch instead of a blank report.
- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)app {
  (void)app;
  return NO;
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)loadMenuBar {
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"MainMenu" bundle:[NSBundle mainBundle]];
  [nib instantiateWithOwner:self topLevelObjects:NULL];
  [self populateSamplesMenu];
  if (!_updater.available) {
    NSMenu *appMenu = [[_mainMenu itemAtIndex:0] submenu];
    NSMenuItem *check = [appMenu itemWithTag:RDLCheckForUpdatesTag];
    if (check) [appMenu removeItem:check];
  }
  [NSApp setMainMenu:_mainMenu];
}

- (IBAction)checkForUpdates:(id)sender {
  [_updater checkForUpdates:sender];
}

- (void)populateSamplesMenu {
  [_samplesMenu removeAllItems];
  NSArray *catalog = [RDLSamples catalog];
  for (NSInteger i = 0; i < (NSInteger)[catalog count]; i++) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:catalog[i][@"title"]
                                                  action:@selector(openSample:)
                                           keyEquivalent:@""];
    [item setTag:i];
    [item setTarget:self];
    [_samplesMenu addItem:item];
  }
}

#pragma mark - Which report is in front

- (RDLDocument *)currentDocument {
  NSDocumentController *controller = [NSDocumentController sharedDocumentController];
  NSDocument *doc = [controller currentDocument];
  if ([doc isKindOfClass:[RDLDocument class]])
    return (RDLDocument *)doc;
  // Nothing may be in front while a panel is up or before the window is key;
  // with exactly one report open, it is the one meant.
  NSArray<NSDocument *> *open = [controller documents];
  if ([open count] == 1 && [open[0] isKindOfClass:[RDLDocument class]])
    return (RDLDocument *)open[0];
  return nil;
}

- (RDLEditingContext *)currentContext {
  return [self currentDocument].context;
}

- (RDLDocument *)openDocumentWithReport:(RDLReport *)report {
  return [self openDocumentWithReport:report originURL:nil];
}

- (RDLDocument *)openDocumentWithReport:(RDLReport *)report originURL:(NSURL *)originURL {
  RDLDocument *doc = [[RDLDocument alloc] initWithReport:report];
  // Untitled, but remembers its folder so the documents it names resolve.
  doc.originURL = originURL;
  [[NSDocumentController sharedDocumentController] addDocument:doc];
  [doc makeWindowControllers];
  [doc showWindows];
  [[_welcome window] orderOut:nil];
  return doc;
}

#pragma mark - Opening

- (void)newReportThenDesigner:(id)sender {
  (void)sender;
  RDLNewReportOutcome *outcome = [RDLNewReportPanel run];
  if (outcome == nil)
    return;
  [self openDocumentWithReport:outcome.report];
}

- (void)newDocument:(id)sender {
  [self newReportThenDesigner:sender];
}

- (void)openSample:(NSMenuItem *)sender {
  NSArray *cat = [RDLSamples catalog];
  NSInteger i = [sender tag];
  if (i < 0 || i >= (NSInteger)[cat count])
    return;
  NSString *sampleId = cat[(NSUInteger)i][@"id"];
  RDLReport *report = [RDLSamples reportWithId:sampleId];
  if (report == nil) {
    [self presentError:[NSError errorWithDomain:@"RDLDesigner" code:1 userInfo:@{
                         NSLocalizedDescriptionKey :
                             [NSString stringWithFormat:@"The sample file for '%@' is missing "
                                                        @"from this application.", sampleId]}]
                 title:@"Could not open the sample"];
    return;
  }
  [self openDocumentWithReport:report originURL:[RDLSamples URLForSampleWithId:sampleId]];
}

- (void)showDesigner:(id)sender {
  (void)sender;
  RDLDocument *doc = [self currentDocument];
  if (doc == nil) {
    [self newReportThenDesigner:sender];
    return;
  }
  [doc showWindows];
  [[_welcome window] orderOut:nil];
}

- (void)showGenerator:(id)sender {
  (void)sender;
  RDLDocument *doc = [self currentDocument];
  if (doc == nil)
    doc = [self openDocumentWithReport:[RDLSamples blankReport]];
  // A different report gets a different generator window.
  if (_generator != nil && _generator.reportDocument != doc) {
    [[_generator window] close];
    _generator = nil;
  }
  if (_generator == nil)
    _generator = [[RDLGeneratorWindow alloc] initWithDocument:doc];
  [[_generator window] makeKeyAndOrderFront:nil];
  [[_welcome window] orderOut:nil];
}

- (void)showLibrary:(id)sender {
  (void)sender;
  if (_welcome == nil)
    _welcome = [[RDLWelcomeWindow alloc] init];
  [[_welcome window] makeKeyAndOrderFront:nil];
}

#pragma mark - Menu fallbacks

// Reached only when no window handled them.

- (void)presentError:(NSError *)error title:(NSString *)title {
  NSAlert *a = [[NSAlert alloc] init];
  [a setMessageText:title];
  [a setInformativeText:error.localizedDescription ?: @""];
  [a runModal];
}

- (void)preview:(id)sender {
  for (NSWindowController *wc in [[self currentDocument] windowControllers])
    if ([wc isKindOfClass:[RDLDesignerWindow class]]) {
      [(RDLDesignerWindow *)wc showPreview:sender];
      return;
    }
}

- (void)exportPDF:(id)sender {
  for (NSWindowController *wc in [[self currentDocument] windowControllers])
    if ([wc isKindOfClass:[RDLDesignerWindow class]]) {
      [(RDLDesignerWindow *)wc exportPDF:sender];
      return;
    }
}

- (void)delete:(id)sender {
  (void)sender;
  [[self currentContext] deleteSelectedItem];
}

- (void)addElement:(id)sender {
  for (NSWindowController *wc in [[self currentDocument] windowControllers])
    if ([wc isKindOfClass:[RDLDesignerWindow class]]) {
      [[wc window] makeKeyAndOrderFront:nil];
      [(RDLDesignerWindow *)wc addElement:sender];
      return;
    }
}

- (void)toggleGroupsPane:(id)sender {
  for (NSWindowController *wc in [[self currentDocument] windowControllers])
    if ([wc isKindOfClass:[RDLDesignerWindow class]]) {
      [(RDLDesignerWindow *)wc toggleGroupsPane:sender];
      return;
    }
}

- (void)toggleParametersPane:(id)sender {
  for (NSWindowController *wc in [[self currentDocument] windowControllers])
    if ([wc isKindOfClass:[RDLDesignerWindow class]]) {
      [(RDLDesignerWindow *)wc toggleParametersPane:sender];
      return;
    }
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
  if (sel_isEqual([item action], @selector(checkForUpdates:))) return _updater.canCheckForUpdates;
  if (sel_isEqual([item action], @selector(toggleGroupsPane:))) {
    for (NSWindowController *wc in [[self currentDocument] windowControllers])
      if ([wc isKindOfClass:[RDLDesignerWindow class]]) {
        [item setState:[(RDLDesignerWindow *)wc groupsPaneIsShowing] ? NSOnState : NSOffState];
        return YES;
      }
    [item setState:NSOffState];
    return NO;
  }
  if (sel_isEqual([item action], @selector(toggleParametersPane:))) {
    for (NSWindowController *wc in [[self currentDocument] windowControllers])
      if ([wc isKindOfClass:[RDLDesignerWindow class]]) {
        [item setState:[(RDLDesignerWindow *)wc parametersPaneIsShowing] ? NSOnState : NSOffState];
        return YES;
      }
    [item setState:NSOffState];
    return NO;
  }
  if (sel_isEqual([item action], @selector(toggleGrid:))) {
    RDLEditingContext *ctx = [self currentContext];
    [item setState:ctx.showsGrid ? NSOnState : NSOffState];
    return ctx != nil;
  }
  return YES;
}

- (void)toggleGrid:(id)sender {
  (void)sender;
  [[self currentContext] toggleGrid];
}

- (void)zoomIn:(id)sender {
  (void)sender;
  [[self currentContext] zoomIn];
}

- (void)zoomOut:(id)sender {
  (void)sender;
  [[self currentContext] zoomOut];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app {
  (void)app;
  return YES;
}

@end
