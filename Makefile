.PHONY: all build test app install uninstall clean

TESTING := /Library/Developer/CommandLineTools/Library/Developer
TEST_FLAGS := -Xswiftc -F -Xswiftc $(TESTING)/Frameworks -Xlinker -F -Xlinker $(TESTING)/Frameworks \
	-Xlinker -rpath -Xlinker $(TESTING)/Frameworks -Xlinker -rpath -Xlinker $(TESTING)/usr/lib

all: app

build:           ## リリースビルド
	swift build --build-system native -c release

test:            ## テスト
	swift test --build-system native $(TEST_FLAGS)

app:             ## build/ClipboardManager.app を作って署名する
	sh scripts/build-app.sh

install: app     ## ~/Applications に入れて起動する
	sh scripts/install.sh build/ClipboardManager.app

uninstall:       ## アプリを終了して削除する (履歴は残す)
	sh scripts/uninstall.sh

clean:
	rm -rf .build build
