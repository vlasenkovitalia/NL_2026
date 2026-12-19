# 5.4 Конвертация GPS-треков из GPX в CSV (Clojure)

## Постановка задачи

5.4 Конвертация GPS-треков из GPX в CSV (Clojure). Из XML-документа GPX 1.1 извлекаются координаты точек трека, высота и время. Каждая точка записывается отдельной строкой CSV, отсутствующие необязательные поля остаются пустыми. Используется штатный модуль clojure.xml для разбора XML при условии согласования его использования с преподавателем.

## Необходимые инструменты

Clojure 1.12.0 и OpenJDK 25.0.5.1 в Ubuntu/WSL, Python 3.13.3 в Windows для тестов. Использование штатного `clojure.xml` требует согласования с преподавателем согласно плану.

## Запуск и проверка

Из папки задания в PowerShell. Выходной файл должен быть новым; при повторном запуске используйте другое имя.

```powershell
wsl --exec clojure -e "(clojure-version)"
wsl java -version
New-Item -ItemType Directory -Force output | Out-Null
wsl clojure src/main.clj tests/track.gpx output/track.csv
Get-Content output/track.csv
python tests/test.py
```

## Формат входных и выходных данных

GPX 1.1 с пространством имён `http://www.topografix.com/GPX/1/1`. Извлекаются только точки `trk/trkseg/trkpt` в исходном порядке; маршрутные точки и путевые отметки не переносятся. CSV UTF-8 с заголовком `latitude,longitude,elevation,time`. Координаты обязательны, отсутствующие высота и время остаются пустыми. Полная проверка GPX по XSD не выполняется.

## Видеодемонстрация

https://drive.google.com/file/d/1R0ui_OmKkT9kAYD41yCeEfx7KK95XR62/view?usp=sharing
