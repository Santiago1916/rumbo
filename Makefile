.DEFAULT_GOAL := help
.PHONY: help test core-test watch-test ios-project ios-build ios-test watch-env validate demo preview gifs

ENV ?= development
SCHEME = $(if $(filter production,$(ENV)),Rumbo Production,Rumbo Development)
# El primer iPhone disponible: los nombres cambian con cada versión de Xcode.
SIMULATOR = $(shell xcrun simctl list devices available | grep -m1 iPhone | grep -oE '[0-9A-F-]{36}')

help: ## Muestra los comandos
	@awk 'BEGIN {FS = ":.*## "} /^[a-z-]+:.*## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

test: core-test watch-test ios-test ## Corre todas las pruebas

core-test: ## Prueba rutas, seguimiento y mapa
	swift test --package-path core

watch-test: ## Prueba la app del reloj con un viaje grabado
	node watch/tools/configure.mjs development --check
	node watch/tools/check.mjs watch/tools/fixtures/cali.jsonl

ios-project: ## Genera el proyecto de Xcode
	cd ios && xcodegen generate --quiet

ios-build: ios-project ## Compila la app de iPhone (ENV=development|production)
	xcodebuild build -quiet -project ios/Rumbo.xcodeproj -scheme "$(SCHEME)" \
		-destination 'generic/platform=iOS Simulator' -derivedDataPath ios/build CODE_SIGNING_ALLOWED=NO

ios-test: ios-project ## Prueba la app de iPhone en el simulador
	xcodebuild test -quiet -project ios/Rumbo.xcodeproj -scheme "Rumbo Development" \
		-destination 'id=$(SIMULATOR)' -derivedDataPath ios/build

watch-env: ## Apunta el reloj a un ambiente (ENV=development|production)
	node watch/tools/configure.mjs $(ENV)

validate: ## Simula seis viajes reales por Cali con ruido de GPS y giros omitidos (usa la red)
	swift run --package-path core rumbo-simulate validar

demo: ## Regenera el viaje de demostración del reloj (usa la red)
	swift run --package-path core rumbo-simulate demo $(CURDIR)/watch/entry/src/main/js/MainAbility/common/demo-trip.js

gifs: ## Regenera los GIF del README (necesita Chrome y Pillow; usa la red)
	swift run --package-path core rumbo-simulate desvio $(CURDIR)/core/.build/desvio.jsonl
	python3 docs/gifs.py watch/tools/fixtures/cali.jsonl core/.build/desvio.jsonl

preview: ## Graba un viaje real por Cali y regenera docs/preview.html (usa la red)
	swift run --package-path core rumbo-simulate viaje $(CURDIR)/watch/tools/fixtures/cali.jsonl
	node watch/tools/check.mjs watch/tools/fixtures/cali.jsonl docs/preview.html
