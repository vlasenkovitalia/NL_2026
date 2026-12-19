# 3.2 Удаление метаданных EXIF из JPEG-файла без перекодирования изображения (Swift)

## Постановка задачи

3.2 Удаление метаданных EXIF из JPEG-файла без перекодирования изображения (Swift). Программа получает имена исходного и нового JPEG-файлов, последовательно читает маркеры и длины сегментов до начала единственного скана изображения. Сегменты APP1 с сигнатурой Exif пропускаются, остальные данные копируются без изменений. Поддерживаются baseline JPEG с одним сканом; неподдерживаемые структуры и повреждённые длины отклоняются. Выводится число удалённых сегментов и байтов. Проверка выполняется на копиях фотографий с EXIF, без EXIF и с повреждённым заголовком: ExifTool используется только для проверки отсутствия EXIF, а сжатые данные сравниваются побайтово. Удаление EXIF не означает удаления всех метаданных; тег ориентации также может быть потерян.

## Необходимые инструменты

Swift 6.4 (`swift-6.4-RELEASE`, `x86_64-unknown-linux-gnu`) в Docker (образ `swift:6.4.0-noble`), Docker Desktop с Linux-контейнерами. Foundation входит в стандартную поставку Swift. ExifTool 13.69 используется только для проверки отсутствия EXIF: https://exiftool.org/.

```powershell
docker run --rm swift:6.4.0-noble swiftc --version
exiftool -ver
```

## Сборка и запуск

Из папки задания в PowerShell:

```powershell
New-Item -ItemType Directory -Force output | Out-Null
$mount = "type=bind,source=$($PWD.Path),target=/workspace"
docker run --rm --mount $mount -w /workspace swift:6.4.0-noble swiftc -swift-version 6 -O src/main.swift -o output/jpeg_exif
docker run --rm --mount $mount -w /workspace swift:6.4.0-noble ./output/jpeg_exif --test
docker run --rm --mount $mount -w /workspace swift:6.4.0-noble ./output/jpeg_exif tests/with_exif.jpg output/clean.jpg
docker run --rm --mount $mount -w /workspace swift:6.4.0-noble ./output/jpeg_exif tests/no_exif.jpg output/unchanged.jpg
docker run --rm --mount $mount -w /workspace swift:6.4.0-noble ./output/jpeg_exif tests/broken.jpg output/broken_result.jpg
docker run --rm --mount $mount -w /workspace swift:6.4.0-noble ./output/jpeg_exif tests/progressive.jpg output/progressive_result.jpg
```

Последние две команды должны завершиться ошибкой. Проверка отсутствия EXIF:

```powershell
exiftool -G1 -a -s -EXIF:all tests/with_exif.jpg
exiftool -G1 -a -s -EXIF:all output/clean.jpg
exiftool -G1 -a -s -EXIF:all output/unchanged.jpg
```

Побайтовое сравнение с эталоном:

```powershell
fc.exe /b tests/no_exif.jpg output/clean.jpg
fc.exe /b tests/no_exif.jpg output/unchanged.jpg
```

## Формат входных данных

Два аргумента: исходный JPEG и имя нового файла. Поддерживается 8-битный baseline JPEG с одним сканом всех компонентов; progressive JPEG, повреждённые длины, отсутствующий EOI и данные после EOI отклоняются. Существующий выходной файл не перезаписывается. Удаляются только сегменты APP1 с сигнатурой `Exif\0\0`; остальные данные, включая XMP и комментарии, сохраняются. Ориентация может быть потеряна. Тестовые фотографии — уменьшенные копии снимка NASA (Eileen Collins, `skimage.data.astronaut`) с добавленными тестовыми метаданными, без EXIF и с повреждённым заголовком.

## Видеодемонстрация

https://drive.google.com/file/d/1RM617Eotc02AWN-5abG3ji98hLuGfe3v/view?usp=sharing
