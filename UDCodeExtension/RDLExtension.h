/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import <UDCodeKit/UDExtension.h>

// UDCode's RDL extension: .rdl and .rdlc reports in RDLKitUI's designer, the document's text being the report.
@interface RDLExtension : NSObject <UDExtension>
+ (NSArray<NSMenuItem *> *)editorMenuItems;
@end
