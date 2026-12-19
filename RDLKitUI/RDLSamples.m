/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLSamples.h"
#import "RDLKit.h"

// One folder, so the subreport pair and their shared document resolve beside each other.
static NSString *const kRDLSamplesDirectory = @"Samples";

@implementation RDLSamples

+ (NSBundle *)bundle {
  // A test bundle when it holds them, else the application.
  NSBundle *own = [NSBundle bundleForClass:[self class]];
  if ([own URLForResource:@"Samples" withExtension:@"plist" subdirectory:kRDLSamplesDirectory])
    return own;
  return [NSBundle mainBundle];
}

+ (NSArray<NSDictionary *> *)catalog {
  static NSArray *catalog = nil;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSURL *url = [[self bundle] URLForResource:@"Samples"
                                 withExtension:@"plist"
                                  subdirectory:kRDLSamplesDirectory];
    catalog = url ? [NSArray arrayWithContentsOfURL:url] : nil;
    if (catalog == nil) {
      NSLog(@"RDLSamples: no Samples/Samples.plist in %@", [[self bundle] bundlePath]);
      catalog = @[];
    }
  });
  return catalog;
}

+ (NSDictionary *)entryWithId:(NSString *)sampleId {
  for (NSDictionary *entry in [self catalog])
    if ([entry[@"id"] isEqualToString:sampleId ?: @""])
      return entry;
  return nil;
}

+ (NSURL *)URLForSampleWithId:(NSString *)sampleId {
  NSString *file = [self entryWithId:sampleId][@"file"];
  if ([file length] == 0)
    return nil;
  return [[self bundle] URLForResource:file
                         withExtension:@"rdl"
                          subdirectory:kRDLSamplesDirectory];
}

+ (RDLReport *)reportWithId:(NSString *)sampleId {
  NSURL *url = [self URLForSampleWithId:sampleId];
  if (url == nil) {
    NSLog(@"RDLSamples: no sample file for '%@'", sampleId);
    return nil;
  }
  NSError *error = nil;
  NSString *xml = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error];
  RDLReport *report = xml ? [RDLParser reportFromXMLString:xml error:&error] : nil;
  if (report == nil) {
    NSLog(@"RDLSamples: %@ could not be read: %@", [url lastPathComponent],
          error.localizedDescription);
    return nil;
  }
  // Samples come with their data; nothing remote is fetched.
  RDLDataBinder *binder =
      [[RDLDataBinder alloc] initWithBaseURL:[url URLByDeletingLastPathComponent]];
  [binder bindReport:report error:NULL];
  RDLSubreportLoader *subreports =
      [[RDLSubreportLoader alloc] initWithBaseURL:[url URLByDeletingLastPathComponent]];
  [subreports loadSubreportsInReport:report error:NULL];
  return report;
}

// A body and nothing else, as Report Builder's blank report.
+ (RDLReport *)blankReport {
  RDLReport *blank = [RDLReport emptyReportNamed:@"Untitled"];
  blank.reportDescription = @"";
  return blank;
}

+ (RDLReport *)atelierInvoice {
  return [self reportWithId:@"invoice"];
}

+ (RDLReport *)packingSlip {
  return [self reportWithId:@"packing"];
}

+ (RDLReport *)salesLedger {
  return [self reportWithId:@"ledger"];
}

+ (RDLReport *)studioRoster {
  return [self reportWithId:@"roster"];
}

+ (RDLReport *)workshopByFinish {
  return [self reportWithId:@"finish"];
}

+ (RDLReport *)regionalSales {
  return [self reportWithId:@"crosstab"];
}

+ (RDLReport *)kilnLog {
  return [self reportWithId:@"kiln"];
}

+ (RDLReport *)harborManifest {
  return [self reportWithId:@"manifest"];
}

+ (RDLReport *)harborDispatch {
  return [self reportWithId:@"dispatch"];
}

@end
