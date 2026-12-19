# 5.3 Конвертация числовой матрицы из CSV в разреженный формат Matrix Market (Scala)

## Постановка задачи

5.3 Конвертация числовой матрицы из CSV в разреженный формат Matrix Market (Scala). Программа читает прямоугольную числовую матрицу из CSV без заголовка, проверяет одинаковое количество столбцов и корректность конечных числовых значений. Формируется файл .mtx в формате Matrix Market (coordinate real general): заголовок, число строк, столбцов и ненулевых элементов, затем тройки из номера строки, номера столбца и значения каждого ненулевого элемента. Индексы начинаются с единицы, нулевые значения не записываются. Проверяются прямоугольные матрицы, полностью нулевая матрица, отрицательные и дробные значения, некорректный ввод. Результат сверяется с исходной матрицей после чтения файла независимым инструментом scipy.io.mmread, используемым только для тестирования. Формат описан на https://math.nist.gov/MatrixMarket/formats.html.

## Необходимые инструменты

Scala 3.10.1 (версия по умолчанию), Scala code runner 1.18.0, Oracle JDK 25 LTS, Python 3.13.3 и SciPy 1.18.1 (только для проверки; NumPy устанавливается вместе с SciPy). Установка Scala: https://www.scala-lang.org/download/.

## Запуск и проверка

Из папки задания в PowerShell. При необходимости укажите фактический путь к установленному JDK в JAVA_HOME. Выходной файл должен быть новым; при повторном запуске используйте другое имя.

```powershell
$env:JAVA_HOME = "C:\Program Files\Java\jdk-25"
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
scala version
java -version
python -m pip install scipy
New-Item -ItemType Directory -Force output/scala-workspace | Out-Null
scala run src/main.scala --jvm system --server=false --workspace output/scala-workspace -- tests/matrix.csv output/matrix.mtx
Get-Content output/matrix.mtx
python tests/test.py
```

## Формат входных и выходных данных

CSV UTF-8 без заголовка: непустая прямоугольная матрица, разделитель — запятая, десятичная точка, допускаются знак и научная запись, пробелы вокруг чисел игнорируются. Числа читаются как Double; NaN, бесконечность, переполнение и округление ненулевого числа до нуля отклоняются. Выход — Matrix Market coordinate real general, индексы с единицы. https://math.nist.gov/MatrixMarket/formats.html.

## Видеодемонстрация

https://drive.google.com/file/d/1_Wn7tU1TySZcmraPED9rP59rdSiYZtgI/view?usp=sharing
