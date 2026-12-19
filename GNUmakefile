# GNUstep build: make, make check, make install. macOS: Makefile.apple.
ifeq ($(GNUSTEP_MAKEFILES),)
  $(error Set GNUSTEP_MAKEFILES (source GNUstep.sh). macOS: make -f Makefile.apple)
endif

include $(GNUSTEP_MAKEFILES)/common.make

PACKAGE_NAME = RDLKit
SUBPROJECTS = RDLKit RDLKitUI RDLGen RDLDesigner
# UDCode's RDL extension, only where UDCode's SDK is installed.
ifneq ($(wildcard $(GNUSTEP_LOCAL_HEADERS)/UDCodeKit/UDExtension.h $(GNUSTEP_SYSTEM_HEADERS)/UDCodeKit/UDExtension.h),)
SUBPROJECTS += UDCodeExtension
endif

include $(GNUSTEP_MAKEFILES)/aggregate.make

XVFB = $(if $(DISPLAY),,$(shell command -v xvfb-run >/dev/null 2>&1 && echo xvfb-run -a))
RDL_RUN = LD_LIBRARY_PATH="$(CURDIR)/RDLKit/$(GNUSTEP_OBJ_DIR_NAME):$(CURDIR)/RDLKitUI/$(GNUSTEP_OBJ_DIR_NAME)$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}" \
  PATH="$(CURDIR)/RDLKit/$(GNUSTEP_OBJ_DIR_NAME):$(CURDIR)/RDLKitUI/$(GNUSTEP_OBJ_DIR_NAME):$$PATH"

# Suites under AddressSanitizer, except on Windows: MSYS2 can't link the bundle
# (runtime and libc++ import libraries collide), and there is no LD_PRELOAD.
RDL_SANITIZE = $(if $(filter Windows_NT,$(OS)),,SANITIZE=1)
check::
	Scripts/check-imports.sh
	$(XVFB) $(MAKE) -C RDLKitTests run-tests $(RDL_SANITIZE)
	$(XVFB) $(MAKE) -C RDLDesignerTests run-tests $(RDL_SANITIZE)
	$(XVFB) $(MAKE) -C RDLDesignerUITests run-tests
	$(if $(filter UDCodeExtension,$(SUBPROJECTS)),$(XVFB) $(MAKE) -C UDCodeExtension/Tests run-tests)
	$(RDL_RUN) XVFB="$(XVFB)" Scripts/rdlgen-smoke.sh RDLGen/$(GNUSTEP_OBJ_DIR_NAME)/rdlgen
	$(MAKE) -C Examples/ReportHost self-test
	@stage=$$(mktemp -d) && \
	  $(MAKE) -C RDLKit install DESTDIR=$$stage > $$stage.log 2>&1 && \
	  $(MAKE) -C RDLKitUI install DESTDIR=$$stage >> $$stage.log 2>&1 \
	  || { cat $$stage.log; rm -rf $$stage $$stage.log; exit 1; }; \
	  Scripts/installcheck.sh gnustep $$stage; status=$$?; rm -rf $$stage $$stage.log; exit $$status

after-clean::
	$(MAKE) -C Examples/ReportHost clean
	$(MAKE) -C RDLKitTests clean
	$(MAKE) -C RDLDesignerTests clean
	$(MAKE) -C RDLDesignerUITests clean
	-$(MAKE) -C UDCodeExtension/Tests clean
