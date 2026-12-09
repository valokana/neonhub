-- Пример конфига. Скопируй в config.lua и заполни.
-- Загрузчик скачивает config.lua из репозитория, если он там есть.
return {
	-- Адрес вебхука Discord (Server Settings -> Integrations -> Webhooks).
	-- Пустая строка = вебхуки выключены.
	webhook = "",

	-- Счётчик запусков на abacus.jasoncameron.dev.
	-- Придумай свой namespace, иначе цифры будут общими с чужими запусками.
	counter = { namespace = "" },

	-- Необязательно: какие поля показывать в сообщении о запуске.
	-- Если блок не задан, показываются все поля.
	-- fields = {
	-- 	player = true, userId = true, game = true, server = true,
	-- 	executor = true, platform = true, time = true, counter = true,
	-- },
}
