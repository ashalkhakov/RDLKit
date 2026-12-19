#import <Foundation/Foundation.h>
#import "RDLBackend.h"
#import "RDLExpression.h"
@class RDLReport;
@class RDLLaidOutPage;
@class RDLRenderEnvironment;

// Pipeline: bind data, lay out (expanding tablixes), then hand the pages to a backend.
@interface RDLGenerator : NSObject
// Fields are inferred from the first row only when the dataset declares none: allKeys is unordered.
+ (BOOL)bindJSONString:(NSString *)json
             toDataSet:(NSString *)name
              inReport:(RDLReport *)report
                 error:(NSError **)error;
// One KVC-compliant object per row; an undeclared dataset is added.
+ (BOOL)bindRows:(NSArray *)rows
       toDataSet:(NSString *)name
        inReport:(RDLReport *)report
           error:(NSError **)error;
+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                   parameters:(NSDictionary<NSString *, NSString *> *)params;
// nil `userLanguage` is this machine's culture; a report that names its own Language keeps it.
+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                   parameters:(NSDictionary<NSString *, NSString *> *)params
                                 userLanguage:(NSString *)userLanguage;
+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                   parameters:(NSDictionary<NSString *, NSString *> *)params
                                  environment:(RDLRenderEnvironment *)environment;
+ (NSArray<id<RDLBackend>> *)backends;
// For Globals!RenderFormat.
+ (RDLRenderFormat)renderFormatForBackend:(id<RDLBackend>)backend;
+ (id<RDLBackend>)backendNamed:(NSString *)name;
+ (NSData *)renderPages:(NSArray<RDLLaidOutPage *> *)pages
                  title:(NSString *)title
            usingBackend:(id<RDLBackend>)backend;
+ (NSData *)renderReport:(RDLReport *)report
              parameters:(NSDictionary<NSString *, NSString *> *)params
             usingBackend:(id<RDLBackend>)backend;
+ (NSData *)renderReport:(RDLReport *)report
              parameters:(NSDictionary<NSString *, NSString *> *)params
             usingBackend:(id<RDLBackend>)backend
            userLanguage:(NSString *)userLanguage;
+ (NSData *)renderReport:(RDLReport *)report
              parameters:(NSDictionary<NSString *, NSString *> *)params
             usingBackend:(id<RDLBackend>)backend
             environment:(RDLRenderEnvironment *)environment;
+ (NSData *)PDFForReport:(RDLReport *)report
              parameters:(NSDictionary<NSString *, NSString *> *)params;
+ (NSString *)HTMLStringForReport:(RDLReport *)report
                       parameters:(NSDictionary<NSString *, NSString *> *)params;
+ (NSData *)HTMLForReport:(RDLReport *)report
               parameters:(NSDictionary<NSString *, NSString *> *)params;
+ (NSData *)PDFFromXML:(NSString *)xml
            parameters:(NSDictionary<NSString *, NSString *> *)params
                 error:(NSError **)error;
+ (NSString *)HTMLFromXML:(NSString *)xml
               parameters:(NSDictionary<NSString *, NSString *> *)params
                    error:(NSError **)error;
@end
