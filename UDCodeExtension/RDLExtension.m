/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLExtension.h"
#import <UDCodeKit/UDCodeDocument.h>
#import <UDCodeKit/UDLanguageMode.h>
#import <UDCodeKit/UDCommands.h>
#import <UDCodeKit/UDWorkbench.h>
#import "RDLEditorViewController.h"
#import "RDLSamples.h"
#import "RDLKit.h"

NSString *const RDLNewReportCommand = @"rdl.newReport";

@implementation RDLExtension

+ (NSString *)blankReportText {
  return [RDLWriter XMLStringFromReport:[RDLSamples blankReport]];
}

+ (NSArray<NSMenuItem *> *)editorMenuItems {
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLEditorMenus"
                                        bundle:[NSBundle bundleForClass:[RDLExtension class]]];
  NSArray *objects = nil;
  // gnustep-gui's NSNib rejects a nil owner.
  if (![nib instantiateWithOwner:[[NSObject alloc] init] topLevelObjects:&objects])
    return @[];
  for (id object in objects) {
    if ([object isKindOfClass:[NSMenu class]]) {
      NSArray *items = [[(NSMenu *)object itemArray] copy];
      [(NSMenu *)object removeAllItems];
      return items;
    }
  }
  return @[];
}

- (void)extensionDidLoad:(NSBundle *)bundle {
  (void)bundle;
  // New Report: a blank report, untitled, in the window's designer.
  [[UDCommandRegistry sharedRegistry] registerCommand:RDLNewReportCommand
                                              handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
    (void)arguments;
    [workbench openUntitledDocumentWithText:[RDLExtension blankReportText] languageMode:@"rdl"];
    return nil;
  }];
}

- (void)extensionWillUnload:(NSBundle *)bundle {
  (void)bundle;
}

// Nothing of its own: the grammar is the XML mode's (LanguageInfo.plist's grammarOf).
- (const void *)languageFuncForIdentifier:(NSString *)identifier {
  (void)identifier;
  return NULL;
}

- (NSViewController *)workbench:(id<UDWorkbench>)workbench
              editorForDocument:(UDCodeDocument *)document {
  if (![document.languageMode.identifier isEqualToString:@"rdl"])
    return nil;
  return [[RDLEditorViewController alloc] initWithDocument:document workbench:workbench];
}

- (NSArray<NSMenuItem *> *)editorMenuItemsForWorkbench:(id<UDWorkbench>)workbench {
  (void)workbench;
  return [RDLExtension editorMenuItems];
}

@end
