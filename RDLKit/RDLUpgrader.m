/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLUpgrader.h"
#import "RDLUpgraderSupport.h"

typedef struct {
  RDLSchemaVersion from, to;
  void (*migrate)(NSXMLElement *root);
} RDLMigration;

static const RDLMigration kRDLMigrations[] = {
    {RDLSchemaVersion2003, RDLSchemaVersion2005, RDLMigrate2003To2005},
    {RDLSchemaVersion2005, RDLSchemaVersion2008, RDLMigrate2005To2008},
    {RDLSchemaVersion2008, RDLSchemaVersion2010, RDLMigrate2008To2010},
    {RDLSchemaVersion2010, RDLSchemaVersion2016, RDLMigrate2010To2016},
};
static const NSUInteger kRDLMigrationCount = sizeof(kRDLMigrations) / sizeof(*kRDLMigrations);

static BOOL RDLHolds2005Element(NSXMLElement *el) {
  NSString *name = RDLLN(el);
  if ([name isEqualToString:@"List"] || [name isEqualToString:@"Table"] || [name isEqualToString:@"Matrix"])
    return YES;
  if ([name isEqualToString:@"WritingMode"]) {
    NSString *mode = [RDLTrimmed(el) lowercaseString];
    if ([mode isEqualToString:@"lr-tb"] || [mode isEqualToString:@"tb-rl"] || [mode isEqualToString:@"rl-tb"])
      return YES;
  }
  for (NSXMLElement *child in RDLElems(el))
    if (RDLHolds2005Element(child))
      return YES;
  return NO;
}

static BOOL RDLHolds2003Element(NSXMLElement *root) {
  for (NSString *name in @[ @"MarginTop", @"MarginBottom", @"MarginLeft", @"MarginRight" ])
    if (RDLKid(root, name) != nil)
      return YES;
  return NO;
}

@implementation RDLUpgrader

+ (RDLSchemaVersion)versionOfDocument:(NSXMLDocument *)document {
  NSXMLElement *root = [document rootElement];
  NSString *uri = [root URI] ?: @"";
  // ".../sqlserver/reporting/<year>/<month>/reportdefinition"
  NSRange r = [uri rangeOfString:@"/reporting/"];
  if (r.location == NSNotFound)
    return RDLSchemaVersionUnknown;
  NSString *rest = [uri substringFromIndex:NSMaxRange(r)];
  NSInteger year = [[[rest componentsSeparatedByString:@"/"] firstObject] integerValue];
  switch (year) {
  case 2003:
    return RDLSchemaVersion2003;
  case 2005:
    return RDLSchemaVersion2005;
  case 2008:
    return RDLSchemaVersion2008;
  case 2010:
    return RDLSchemaVersion2010;
  case 2016:
    return RDLSchemaVersion2016;
  default:
    return RDLSchemaVersionUnknown;
  }
}

// Files declare a later grammar than they hold (2005 Lists, 2003 margins, this kit's old sectionless 2010), so the older one wins.
+ (RDLSchemaVersion)grammarOfDocument:(NSXMLDocument *)document {
  RDLSchemaVersion declared = [self versionOfDocument:document];
  // No schema named: read as 2005.
  RDLSchemaVersion version = declared == RDLSchemaVersionUnknown ? RDLSchemaVersion2005 : declared;
  NSXMLElement *root = [document rootElement];
  if (version >= RDLSchemaVersion2010 && RDLKid(root, @"ReportSections") == nil &&
      (RDLKid(root, @"Body") || RDLKid(root, @"Width") || RDLKid(root, @"Page")))
    version = RDLSchemaVersion2008;
  if (version >= RDLSchemaVersion2008 && RDLHolds2005Element(root))
    version = RDLSchemaVersion2005;
  if (version >= RDLSchemaVersion2005 && RDLHolds2003Element(root))
    version = RDLSchemaVersion2003;
  return version;
}

+ (RDLSchemaVersion)upgradeDocument:(NSXMLDocument *)document {
  RDLSchemaVersion declared = [self versionOfDocument:document];
  NSXMLElement *root = [document rootElement];
  if (root == nil)
    return declared;
  RDLSchemaVersion version = [self grammarOfDocument:document];
  for (NSUInteger i = 0; i < kRDLMigrationCount; i++) {
    if (kRDLMigrations[i].from != version)
      continue;
    kRDLMigrations[i].migrate(root);
    version = kRDLMigrations[i].to;
  }
  RDLRepairRDLKitOutput(root);
  return declared;
}

@end
