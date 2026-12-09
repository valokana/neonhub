-- Пример конфига. Скопируй в config.lua и заполни.
-- Загрузчик скачивает config.lua из репозитория, если он там есть.
return {
	-- Адрес вебхука Discord (Server Settings -> Integrations -> Webhooks).
	-- Пустая строка = вебхуки выключены.
	webhook = "",

	-- Счётчик запусков на abacus.jasoncameron.dev.
	-- Придумай свой namespace, иначе цифры будут общими с чужими запусками.
	counter = { namespace = "" },
}
