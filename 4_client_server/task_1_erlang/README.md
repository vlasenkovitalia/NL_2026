# 4.1 Клиент-серверная система случайной жеребьёвки без повторов (Erlang)

## Постановка задачи

 TCP-сервер принимает список уникальных участников и по команде организатора случайно выбирает одного из оставшихся. Выбранный участник исключается из дальнейшей жеребьёвки. Клиенты могут запросить оставшихся участников и результаты. Состояние хранится в одном серверном процессе; сетевые соединения работают через gen_tcp. Проверяются повторная регистрация, исчерпание списка и несколько клиентских запросов: каждый участник может быть выбран только один раз.

## Необходимые инструменты

Erlang/OTP 29 (ERTS 17.1.3; erl, erlc), Python 3.13.3 для тестов.

## Сборка и запуск

PowerShell, из папки задания. Первый терминал (сервер):

```powershell
New-Item -ItemType Directory -Force output | Out-Null
erlc -o output src/draw.erl
erl -noshell -pa output -run draw server 4101
```

Второй терминал (клиент):

```powershell
erl -noshell -pa output -run draw client 4101 REGISTER Alice Bob Carol -s init stop
erl -noshell -pa output -run draw client 4101 DRAW -s init stop
erl -noshell -pa output -run draw client 4101 REMAINING -s init stop
erl -noshell -pa output -run draw client 4101 RESULTS -s init stop
```

Автоматические тесты: Для тестов остановить сервер (Ctrl+C) и запустить заново. В отдельном терминале:

```powershell
python tests/test.py
```

## Формат входных данных

Команды REGISTER name1 name2 ..., DRAW, REMAINING, RESULTS. Имена — уникальные ASCII-токены без пробелов, регистр учитывается. Повторная регистрация отклоняет весь запрос. Состояние сбрасывается при перезапуске сервера. Организатор и клиенты различаются только используемыми командами. Один запрос на TCP-соединение, строка завершается переводом строки. Адрес сервера 127.0.0.1, порт 4101.

## Видеодемонстрация

https://drive.google.com/file/d/13r1z1HNC4J41VNW020o0Z74vNJ95GKZL/view?usp=sharing
