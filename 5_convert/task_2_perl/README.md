# 5.2 Конвертация метаданных шахматных партий из PGN в CSV (Perl)

## Постановка задачи

5.2 Конвертация метаданных шахматных партий из PGN в CSV (Perl). Из текстового PGN-файла в экспортном формате извлекаются заголовочные теги каждой партии: Event, Site, Date, Round, White, Black, Result. На каждую партию формируется строка CSV с корректным экранированием кавычек, запятых и отсутствующих необязательных значений. Текст ходов не переносится и шахматные правила не проверяются; поддерживаются партии без комментариев и вложенных вариантов. Проверка — небольшой набор партий с известными заголовками, чтение итоговой таблицы и сравнение метаданных с независимым PGN-инструментом.

## Необходимые инструменты

Perl 5.42.3, Python 3.13.3 и python-chess 1.999 (chess 1.11.2; только для независимой проверки). Perl для Windows: https://strawberryperl.com/.

## Запуск и проверка

Из папки задания. Для данной установки Perl необходим путь без кириллицы. Если диск X: ещё не подключён, выполнить `subst X: "D:\Политех\NL_2026"`. Если уже подключён, повторять команду не нужно. Выходной файл должен быть новым; при повторном запуске выбрать другое имя или удалить прежний результат.

```powershell
Set-Location X:\5_convert\task_2_perl
perl -v
python -m pip install python-chess
New-Item -ItemType Directory -Force output | Out-Null
perl src/main.pl tests/games.pgn output/games.csv
perl src/main.pl tests/escaping.pgn output/escaping.csv
Get-Content -Encoding utf8 output/games.csv
Get-Content -Encoding utf8 output/escaping.csv
perl src/main.pl tests/broken.pgn output/broken.csv
python tests/test.py
```

## Формат входных и выходных данных

UTF-8 PGN в экспортном формате: один тег на строку, затем текст ходов партии. CSV UTF-8 с заголовком `Event,Site,Date,Round,White,Black,Result`; отсутствующие теги дают пустые поля. Комментарии и варианты не поддерживаются; правила шахмат не проверяются. Тест использует `chess.pgn.read_headers` и стандартный CSV-парсер Python.

## Видеодемонстрация

https://drive.google.com/file/d/1TnGVvI_SYBdRsXuIEWR21PL1MOs6p1Do/view?usp=sharing
