# ROEZFETCH - install helper.   Run `make` to see the targets.

NAME    := roezfetch
PREFIX  ?= /usr/local
BINDIR  ?= $(PREFIX)/bin
INSTALL ?= install

.DEFAULT_GOAL := help
.PHONY: help install install-user uninstall uninstall-user test check

help:
	@echo "ROEZFETCH"
	@echo
	@echo "  sudo make install     install to $(BINDIR)/$(NAME)  (PREFIX=$(PREFIX))"
	@echo "  make install-user     install to ~/.local/bin (no sudo)"
	@echo "  sudo make uninstall   remove $(BINDIR)/$(NAME)"
	@echo "  make uninstall-user   remove ~/.local/bin/$(NAME)"
	@echo "  make test             run the test suite"
	@echo "  make check            syntax check only"
	@echo
	@echo "Options: PREFIX=/opt/roez  DESTDIR=/tmp/stage"

install: check
	$(INSTALL) -d "$(DESTDIR)$(BINDIR)"
	$(INSTALL) -m 755 $(NAME) "$(DESTDIR)$(BINDIR)/$(NAME)"
	@echo "Installed $(DESTDIR)$(BINDIR)/$(NAME)"

install-user:
	@$(MAKE) --no-print-directory install PREFIX="$(HOME)/.local"
	@case ":$$PATH:" in *":$(HOME)/.local/bin:"*) ;; *) echo "Note: add ~/.local/bin to your PATH" ;; esac

uninstall:
	rm -f "$(DESTDIR)$(BINDIR)/$(NAME)"
	@echo "Removed $(DESTDIR)$(BINDIR)/$(NAME)"

uninstall-user:
	@$(MAKE) --no-print-directory uninstall PREFIX="$(HOME)/.local"

check:
	bash -n $(NAME)

test:
	bash tests/run_tests.sh
