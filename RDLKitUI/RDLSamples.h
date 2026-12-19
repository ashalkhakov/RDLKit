/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
@class RDLReport;

// The sample reports: .rdl files in Resources, catalogued in Samples/Samples.plist.
@interface RDLSamples : NSObject
// id, file, title, kicker, blurb, in the order offered.
+ (NSArray<NSDictionary *> *)catalog;
// nil when the resource is missing.
+ (RDLReport *)reportWithId:(NSString *)sampleId;
// Samples open untitled, so this is what their relative names resolve against.
+ (NSURL *)URLForSampleWithId:(NSString *)sampleId;
// Built in code if the resource is missing.
+ (RDLReport *)blankReport;
+ (RDLReport *)atelierInvoice;
+ (RDLReport *)packingSlip;
+ (RDLReport *)salesLedger;
+ (RDLReport *)studioRoster;
+ (RDLReport *)workshopByFinish;
+ (RDLReport *)regionalSales;
+ (RDLReport *)kilnLog;
+ (RDLReport *)harborManifest;
+ (RDLReport *)harborDispatch;
@end
