/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import <UDCodeKit/UDExtension.h>

// File › New › File from Template…'s Report (LanguageInfo.plist's contributes).
extern NSString *const RDLNewReportCommand;

// UDCode's RDL extension: .rdl and .rdlc reports in RDLKitUI's designer, the document's text being the report.
@interface RDLExtension : NSObject <UDExtension>
+ (NSArray<NSMenuItem *> *)editorMenuItems;
// A blank report's text, as RDLDesigner's New Report makes one.
+ (NSString *)blankReportText;
@end
