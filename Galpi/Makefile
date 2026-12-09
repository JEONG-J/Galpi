# Galpi Tuist Makefile
#
# 팀 전원이 동일한 Tuist 버전(mise.toml 고정)으로 작업하기 위한 래퍼입니다.
# mise가 tuist 버전을 관리하므로, 모든 tuist 호출은 `mise exec --` 로 감쌉니다.
#
# 사용법:
#   cd Galpi
#   make bootstrap   # 최초 1회: mise + tuist 설치
#   make generate    # 프로젝트 생성 (가장 자주 쓰는 커맨드)
#   make help        # 전체 타겟 목록

SHELL := /bin/bash
.DEFAULT_GOAL := help

# 기본 스킴은 워크스페이스 전체(Galpi-Workspace) — 모듈이 늘어도 `make test` 한 번으로
# 모든 테스트 타겟을 돈다. 단일 모듈만 볼 때는 SCHEME=GalpiKit 처럼 넘긴다.
SCHEME ?= Galpi-Workspace
WORKSPACE := Galpi.xcworkspace
DESTINATION ?= platform=iOS Simulator,name=iPhone 17 Pro
CONFIGURATION ?= Debug

MISE ?= mise
TUIST := $(MISE) exec -- tuist

# ──────────────────────────────────────────────────────────────
# Help
# ──────────────────────────────────────────────────────────────

.PHONY: help
help: ## 이 도움말 출력
	@awk 'BEGIN {FS = ":.*?## "; printf "\nGalpi Makefile — 사용 가능한 타겟:\n\n"} \
		/^[a-zA-Z_-]+:.*?## / { printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2 } \
		/^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) }' $(MAKEFILE_LIST)
	@echo ""
	@echo "환경 변수 오버라이드 예시:"
	@echo "  make build SCHEME=Galpi                       # 앱만 빌드"
	@echo "  make pick                                     # 스킴 골라서 빌드 (대화형)"
	@echo "  make test-pick                                # 스킴 골라서 테스트 (대화형)"
	@echo "  make build SCHEME=GalpiKit                    # 모듈 단위 빌드"
	@echo "  make test  SCHEME=GalpiKit                    # 모듈 단위 테스트"
	@echo "  make test  DESTINATION='platform=iOS Simulator,name=iPhone 17'"
	@echo "  make build CONFIGURATION=Release"
	@echo ""
	@echo "사용 가능한 스킴 목록:"
	@echo "  xcodebuild -workspace $(WORKSPACE) -list"
	@echo ""

##@ 환경 설정

.PHONY: bootstrap
bootstrap: check-mise ## 최초 환경 구축 (mise로 tuist 설치)
	@echo "▶︎ mise.toml 신뢰 등록..."
	@$(MISE) trust
	@echo "▶︎ mise.toml 도구 설치 중..."
	@$(MISE) install
	@echo "▶︎ tuist 버전 확인"
	@$(TUIST) version
	@echo "bootstrap 완료. 이제 'make generate' 를 실행하세요."

.PHONY: check-mise
check-mise: ## mise 설치 여부 확인
	@if ! command -v $(MISE) >/dev/null 2>&1; then \
		echo "mise 가 설치되어 있지 않습니다."; \
		echo "설치: brew install mise"; \
		echo "셸 설정: https://mise.jdx.dev/getting-started.html"; \
		exit 1; \
	fi

.PHONY: doctor
doctor: check-mise ## 개발 환경 진단
	@echo "── mise ──"; $(MISE) --version
	@echo "── tuist ──"; $(TUIST) version
	@echo "── xcodebuild ──"; xcodebuild -version
	@echo "── mise.toml ──"; cat mise.toml

##@ Tuist

.PHONY: install
install: ## SPM 의존성 설치 (tuist install)
	@$(TUIST) install

.PHONY: generate
generate: ## 워크스페이스/프로젝트 생성
	@$(TUIST) generate --no-open
# Tuist 가 `.icon`(Icon Composer) 파일 참조에 타입을 안 적는다. Xcode 27 은 확장자로 추론하지만
# Xcode Cloud 의 Xcode 는 못 해 아이콘을 actool 입력에서 빼 버린다 — 타입을 직접 박는다.
# shortcut: Tuist 가 `.icon` 타입을 직접 쓰면 이 줄을 지운다.
	@sed -i '' 's|path = Galpi.icon;|lastKnownFileType = folder.iconcomposer.icon; path = Galpi.icon;|' \
		Galpi.xcodeproj/project.pbxproj

.PHONY: gen
gen: generate ## generate 별칭

.PHONY: generate-open
generate-open: generate ## 생성 후 Xcode로 열기
	@open $(WORKSPACE)

.PHONY: edit
edit: ## Tuist 매니페스트 편집 모드
	@$(TUIST) edit

.PHONY: graph
graph: ## 의존성 그래프(graph.png) 생성
	@$(TUIST) graph --format png --output-path .

.PHONY: cache-warm
cache-warm: ## Tuist 바이너리 캐시 워밍업
	@$(TUIST) cache

##@ Xcode

.PHONY: open
open: ## Xcode 워크스페이스 열기
	@if [ ! -d "$(WORKSPACE)" ]; then \
		echo "⚠️  $(WORKSPACE) 없음 → 먼저 'make generate' 실행"; \
		$(MAKE) generate; \
	fi
	@open $(WORKSPACE)

.PHONY: build
build: ## 빌드 ($(CONFIGURATION))
	@xcodebuild \
		-workspace $(WORKSPACE) \
		-scheme $(SCHEME) \
		-configuration $(CONFIGURATION) \
		-destination "$(DESTINATION)" \
		build

.PHONY: pick
pick: ## 스킴을 골라 빌드 (fzf 있으면 fuzzy, 없으면 번호 선택)
	@if [ ! -d "$(WORKSPACE)" ]; then \
		echo "⚠️  $(WORKSPACE) 없음 → 먼저 'make generate' 실행"; \
		exit 1; \
	fi
	@SCHEMES=$$(xcodebuild -workspace $(WORKSPACE) -list 2>/dev/null \
		| awk '/Schemes:/{found=1; next} found && NF{sub(/^[[:space:]]+/, ""); print}'); \
	if [ -z "$$SCHEMES" ]; then \
		echo "스킴을 찾지 못했습니다."; exit 1; \
	fi; \
	if command -v fzf >/dev/null 2>&1; then \
		SCHEME=$$(echo "$$SCHEMES" | fzf --prompt="빌드할 스킴 > " --height=40% --reverse); \
	else \
		echo ""; \
		echo "빌드할 스킴을 선택하세요 (번호 입력, Ctrl+C 취소):"; \
		PS3="> "; \
		IFS=$$'\n'; \
		select s in $$SCHEMES; do \
			SCHEME=$$s; break; \
		done; \
	fi; \
	if [ -z "$$SCHEME" ]; then \
		echo "선택 취소"; exit 1; \
	fi; \
	echo "▶︎ '$$SCHEME' 빌드 시작"; \
	$(MAKE) build SCHEME="$$SCHEME"

.PHONY: test
test: ## 테스트 실행
	@xcodebuild \
		-workspace $(WORKSPACE) \
		-scheme $(SCHEME) \
		-configuration $(CONFIGURATION) \
		-destination "$(DESTINATION)" \
		test

.PHONY: test-pick
test-pick: ## 스킴을 골라 테스트 (fzf 있으면 fuzzy, 없으면 번호 선택)
	@if [ ! -d "$(WORKSPACE)" ]; then \
		echo "⚠️  $(WORKSPACE) 없음 → 먼저 'make generate' 실행"; \
		exit 1; \
	fi
	@SCHEMES=$$(xcodebuild -workspace $(WORKSPACE) -list 2>/dev/null \
		| awk '/Schemes:/{found=1; next} found && NF{sub(/^[[:space:]]+/, ""); print}'); \
	if [ -z "$$SCHEMES" ]; then \
		echo "스킴을 찾지 못했습니다."; exit 1; \
	fi; \
	if command -v fzf >/dev/null 2>&1; then \
		SCHEME=$$(echo "$$SCHEMES" | fzf --prompt="테스트할 스킴 > " --height=40% --reverse); \
	else \
		echo ""; \
		echo "테스트할 스킴을 선택하세요 (번호 입력, Ctrl+C 취소):"; \
		PS3="> "; \
		IFS=$$'\n'; \
		select s in $$SCHEMES; do \
			SCHEME=$$s; break; \
		done; \
	fi; \
	if [ -z "$$SCHEME" ]; then \
		echo "선택 취소"; exit 1; \
	fi; \
	echo "▶︎ '$$SCHEME' 테스트 시작"; \
	$(MAKE) test SCHEME="$$SCHEME"

TEST_SERVER_URL ?= http://127.0.0.1:8080

##@ 정리

.PHONY: clean
clean: ## Tuist Derived/빌드 산출물 제거
	@echo "▶︎ Tuist 생성물 제거"
	@rm -rf Derived
	@rm -rf */Derived
	@rm -rf */*/Derived
	@rm -rf Tuist/.build
	@rm -f graph.dot graph.png
	@echo "▶︎ 생성된 xcodeproj/xcworkspace 제거"
	@find . -maxdepth 3 -name "*.xcodeproj" -not -path "./Tuist/*" -exec rm -rf {} + 2>/dev/null || true
	@find . -maxdepth 3 -name "*.xcworkspace" -not -path "./Tuist/*" -exec rm -rf {} + 2>/dev/null || true
	@echo "clean 완료"

.PHONY: clean-dd
clean-dd: ## 로컬 DerivedData 제거
	@rm -rf .local-derived-data-*
	@echo "로컬 DerivedData 제거 완료"

.PHONY: reset
reset: clean clean-dd ## 전체 초기화 (clean + clean-dd)
	@echo "전체 리셋 완료. 'make generate' 로 다시 생성하세요."

## 제작자 : 제옹
