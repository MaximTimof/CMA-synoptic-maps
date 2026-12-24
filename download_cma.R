library(httr)
library(stringr)

ua <- "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36"
ref <- "https://www.nmc.cn/"

now_utc <- as.POSIXct(format(Sys.time(), tz = "UTC"), tz = "UTC")
date_folder <- format(now_utc, "%Y-%m-%d")
file_path <- file.path("cma_archive", date_folder)
dir.create(file_path, recursive = TRUE, showWarnings = FALSE)

log_file <- file.path(file_path, "download_log.txt")
cat("Start:", format(now_utc, "%Y-%m-%d %H:%M:%S"), "UTC\n", file = log_file, append = TRUE)

# Список страниц NMC (CMA) для парсинга полного комплекта карт
pages <- list(
  # Приземный анализ (Евразия и Китай)
  asia_h000  = "https://nmc.cn",
  china_h000 = "https://www.nmc.cn/publish/observations/china/dm/weatherchart-h000.htm",
  
  # Высотные карты Евразии (925, 850, 700, 500, 200, 100 гПа)
  asia_h925  = "https://nmc.cn",
  asia_h850  = "https://nmc.cn",
  asia_h700  = "https://nmc.cn",
  asia_h500  = "https://nmc.cn",
  asia_h200  = "https://nmc.cn",
  asia_h100  = "https://nmc.cn",
  
  # Карты с наложением спутниковой облачности (850 и 500 гПа)
  cloud_h850 = "https://nmc.cn",
  cloud_h500 = "https://nmc.cn",
  
  # Прогноз осадков на 24, 48 и 72 часа
  rain_24h   = "https://nmc.cn",
  rain_48h   = "https://nmc.cn",
  rain_72h   = "https://nmc.cn"
)

downloaded <- 0

for (code in names(pages)) {
  page_url <- pages[[code]]
  
  resp <- tryCatch(
    GET(page_url, user_agent(ua), add_headers(Referer = ref), timeout(30)),
    error = function(e) NULL
  )
  
  if (is.null(resp) || status_code(resp) != 200) {
    cat("Failed page:", code, "\n", file = log_file, append = TRUE)
    next
  }
  
  html <- content(resp, as = "text", encoding = "UTF-8")
  
  # Вытаскиваем из HTML все ссылки на полноразмерные карты на image.nmc.cn
  # Исключаем миниатюры (_small / _medium), берем оригиналы
  img_urls <- unlist(str_extract_all(html, "https?://image\\.nmc\\.cn/product/[^\"'\\s>]+\\.(png|jpg|PNG|JPG)"))
  img_urls <- unique(img_urls[!grepl("(_small|_medium|thumb)", img_urls, ignore.case = TRUE)])
  
  # Берем только 2 самых свежих срока со страницы (чтобы не выкачивать архив за неделю при каждом запуске)
  img_urls <- head(img_urls, 2)
  
  for (img_url in img_urls) {
    raw_name <- basename(img_url)
    dest_name <- paste0(code, "_", raw_name)
    dest <- file.path(file_path, dest_name)
    
    if (file.exists(dest) && file.size(dest) > 0) next
    
    res <- tryCatch(
      GET(img_url, user_agent(ua), add_headers(Referer = page_url),
          write_disk(dest, overwrite = TRUE), timeout(30)),
      error = function(e) NULL
    )
    
    if (!is.null(res) && status_code(res) == 200 && file.exists(dest) && file.size(dest) > 0) {
      downloaded <- downloaded + 1
      cat("Downloaded:", dest_name, "\n", file = log_file, append = TRUE)
      Sys.sleep(0.5) # Вежливая пауза для китайского CDN
    } else {
      if (file.exists(dest)) unlink(dest)
      cat("Failed img:", dest_name, "\n", file = log_file, append = TRUE)
    }
  }
}

cat("Total downloaded:", downloaded, "\n", file = log_file, append = TRUE)
print(paste("Скачано файлов CMA:", downloaded))
