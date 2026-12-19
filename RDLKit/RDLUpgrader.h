#import <Foundation/Foundation.h>

// Values are the namespace year, so they sort.
typedef NS_ENUM(NSInteger, RDLSchemaVersion) {
  RDLSchemaVersionUnknown = 0, // no recognisable namespace; treated as 2005
  RDLSchemaVersion2003 = 2003,
  RDLSchemaVersion2005 = 2005,
  RDLSchemaVersion2008 = 2008,
  RDLSchemaVersion2010 = 2010, // the grammar RDLReport.h models
  RDLSchemaVersion2016 = 2016  // a superset of 2010; read as-is
};

// Brings an older report definition up to the current grammar in place, as SSRS does, before RDLParser reads it.
// One migration per schema step (RDLMigration<year>.m), then this kit's own old quirks (RDLUpgraderRepairs.m).
@interface RDLUpgrader : NSObject

+ (RDLSchemaVersion)versionOfDocument:(NSXMLDocument *)document;

// What the document is really written in: what it declares, or older where it holds what only an older grammar has.
+ (RDLSchemaVersion)grammarOfDocument:(NSXMLDocument *)document;

// Returns the version the document declared; 2010 or 2016 means it claimed to need nothing.
+ (RDLSchemaVersion)upgradeDocument:(NSXMLDocument *)document;

@end
