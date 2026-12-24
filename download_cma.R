library(httr)
library(stringr)

ua <- "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36"
base_nmc <- paste0("https://nmc.cn", "/publish")
ref <- "https://nmc.cn"

now_utc <- as.POSIXct(format(Sys.time(), tz = "UTC"), tz = "UTC")
date_folder <- format(now_utc, "%Y-%m-%d")
file_path <- file.path("cma_archive", date_folder)
dir.create(file_path, recursive = TRUE, showWarnings = FALSE)

log_file <- file.path(file_path, "download_log.txt")
cat("Start:", format(now_utc, "%Y-%m-%d %H:%M:%S"), "UTC\n", file = log_file, append = TRUE)

# Точные URL с расширением .htm и доменом www.nmc.cn
pages <- list(
  h000_surface = paste0(base_nmc, "/observations/china/dm/weatherchart-h000.htm"),
  h925         = paste0(base_nmc, "/observations/china/dm/weatherchart-h925.htm"),
  h850         = paste0(base_nmc, "/observations/china/dm/weatherchart-h850.htm"),
  h700         = paste0(base_nmc, "/observations/china/dm/weatherchart-h700.htm"),
  h500         = paste0(base_nmc, "/observations/china/dm/weatherchart-h500.htm"),
  h200         = paste0(base_nmc, "/observations/china/dm/weatherchart-h200.htm"),
  h100         = paste0(base_nmc, "/observations/china/dm/weatherchart-h100.htm"),
  rain_24h     = paste0(base_nmc, "/precipitation/1-day.html"),
  rain_48h     = paste0(base_nmc, "/precipitation/2-day.html"),
  rain_72h     = paste0(base_nmc, "/precipitation/3-day.html")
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
  
  # Вытаскиваем ссылки на полноразмерные карты на image.nmc.cn
  img_urls <- unlist(str_extract_all(html, "https?://image\\.nmc\\.cn/product/[^\"'\\s>]+\\.(png|jpg|PNG|JPG)"))
  img_urls <- unique(img_urls[!grepl("(_small|_medium|thumb|base64)", img_urls, ignore.case = TRUE)])
  
  # Для карт анализа (WESA) берем 2 последних срока; для осадков — 1 актуальный прогноз
  limit <- if (grepl("^rain_", code)) 1 else 2
  img_urls <- head(img_urls, limit)
  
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
      Sys.sleep(0.5)
    } else {
      if (file.exists(dest)) unlink(dest)
      cat("Failed img:", dest_name, "\n", file = log_file, append = TRUE)
    }
  }
}

cat("Total downloaded:", downloaded, "\n", file = log_file, append = TRUE)
print(paste("Скачано файлов CMA:", downloaded))
