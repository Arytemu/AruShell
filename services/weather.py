#!/usr/bin/env python3
"""
AruShell Weather Service:
1. Primary: IP geolocation (cached 6h) + Open-Meteo API (fast, reliable, no API key)
2. Fallback: wttr.in JSON API
3. Offline fallback: last successful cache (/tmp/arushell_weather_cache.json)
"""

import json
import os
import sys
import time
import urllib.parse
import urllib.request

GEO_CACHE = "/tmp/arushell_geo.json"
WEATHER_CACHE = "/tmp/arushell_weather_cache.json"
SETTINGS_JSON = os.path.expanduser("~/.config/quickshell/AruShell/settings.json")
UA = "Mozilla/5.0 (X11; Linux x86_64) AruShell/1.2.10"

WMO_RU = {
    0: "Ясно",
    1: "Преимущественно ясно",
    2: "Переменная облачность",
    3: "Пасмурно",
    45: "Туман",
    48: "Изморозь",
    51: "Лёгкая морось",
    53: "Морось",
    55: "Сильная морось",
    56: "Ледяная морось",
    57: "Сильная ледяная морось",
    61: "Небольшой дождь",
    63: "Дождь",
    65: "Сильный дождь",
    66: "Ледяной дождь",
    67: "Сильный ледяной дождь",
    71: "Небольшой снег",
    73: "Снег",
    75: "Снегопад",
    77: "Снежная крупа",
    80: "Кратковременный дождь",
    81: "Ливень",
    82: "Сильный ливень",
    85: "Снежный заряд",
    86: "Сильный снегопад",
    95: "Гроза",
    96: "Гроза с градом",
    99: "Сильная гроза с градом",
}


def fetch_json(url: str, timeout: float = 6.0):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def get_configured_city() -> str:
    if len(sys.argv) > 1 and sys.argv[1].strip():
        return sys.argv[1].strip()
    try:
        cfg = json.load(open(SETTINGS_JSON, encoding="utf-8"))
        return str(cfg.get("weatherCity") or "").strip()
    except Exception:
        return ""


def geocode_city(city_name: str):
    q = urllib.parse.quote(city_name)
    url = f"https://geocoding-api.open-meteo.com/v1/search?name={q}&count=1&language=ru&format=json"
    d = fetch_json(url, timeout=5.0)
    results = d.get("results") or []
    if results:
        r0 = results[0]
        if r0.get("latitude") is not None and r0.get("longitude") is not None:
            return {
                "lat": float(r0["latitude"]),
                "lon": float(r0["longitude"]),
                "city": str(r0.get("name") or city_name).strip(),
                "query": city_name,
            }
    return None


def get_geo():
    cfg_city = get_configured_city()
    try:
        if os.path.isfile(GEO_CACHE) and (time.time() - os.path.getmtime(GEO_CACHE)) < 21600:
            data = json.load(open(GEO_CACHE, encoding="utf-8"))
            if data.get("lat") is not None and data.get("lon") is not None:
                if (data.get("query") or "") == cfg_city:
                    return data
    except Exception:
        pass

    if cfg_city:
        try:
            res = geocode_city(cfg_city)
            if res:
                try:
                    with open(GEO_CACHE, "w", encoding="utf-8") as f:
                        json.dump(res, f, ensure_ascii=False)
                except Exception:
                    pass
                return res
        except Exception:
            pass

    return _get_geo_by_ip()


def _get_geo_by_ip():
    try:
        if os.path.isfile(GEO_CACHE) and (time.time() - os.path.getmtime(GEO_CACHE)) < 21600:
            data = json.load(open(GEO_CACHE, encoding="utf-8"))
            if data.get("lat") is not None and data.get("lon") is not None:
                return data
    except Exception:
        pass

    providers = [
        ("https://ipwho.is/", lambda d: (d.get("latitude"), d.get("longitude"), d.get("city")) if d.get("success", True) else (None, None, "")),
        ("https://ipapi.co/json/", lambda d: (d.get("latitude"), d.get("longitude"), d.get("city"))),
        ("http://ip-api.com/json/?lang=ru", lambda d: (d.get("lat"), d.get("lon"), d.get("city")) if d.get("status") == "success" else (None, None, "")),
    ]
    for url, parser in providers:
        try:
            d = fetch_json(url, timeout=4.5)
            lat, lon, city = parser(d)
            if lat is not None and lon is not None:
                res = {"lat": float(lat), "lon": float(lon), "city": str(city or "").strip(), "query": ""}
                try:
                    with open(GEO_CACHE, "w", encoding="utf-8") as f:
                        json.dump(res, f, ensure_ascii=False)
                except Exception:
                    pass
                return res
        except Exception:
            continue
    return None


def fetch_open_meteo():
    geo = get_geo()
    if not geo:
        return None
    url = (
        f"https://api.open-meteo.com/v1/forecast"
        f"?latitude={geo['lat']:.4f}&longitude={geo['lon']:.4f}"
        f"&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m"
        f"&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset"
        f"&timezone=auto&forecast_days=3"
    )
    d = fetch_json(url, timeout=6.0)
    cur = d.get("current") or {}
    daily = d.get("daily") or {}
    if cur.get("temperature_2m") is None:
        return None

    temp = round(float(cur["temperature_2m"]))
    feels = round(float(cur.get("apparent_temperature", temp)))
    hum = round(float(cur.get("relative_humidity_2m", 0)))
    wind = round(float(cur.get("wind_speed_10m", 0)))
    code = int(cur.get("weather_code", 0))
    desc = WMO_RU.get(code, "Облачно")

    sunrises = daily.get("sunrise") or []
    sunsets = daily.get("sunset") or []
    sunrise = sunrises[0].split("T")[1][:5] if sunrises and "T" in str(sunrises[0]) else ""
    sunset = sunsets[0].split("T")[1][:5] if sunsets and "T" in str(sunsets[0]) else ""

    dates = daily.get("time") or []
    mins = daily.get("temperature_2m_min") or []
    maxs = daily.get("temperature_2m_max") or []
    codes = daily.get("weather_code") or []

    forecast = []
    for i in range(min(3, len(dates))):
        label = "Сегодня" if i == 0 else ("Завтра" if i == 1 else str(dates[i])[5:])
        mn = f"{round(float(mins[i]))}°" if i < len(mins) and mins[i] is not None else ""
        mx = f"{round(float(maxs[i]))}°" if i < len(maxs) and maxs[i] is not None else ""
        fc_desc = WMO_RU.get(int(codes[i]), "") if i < len(codes) and codes[i] is not None else ""
        forecast.append({"date": label, "min": mn, "max": mx, "desc": fc_desc})

    return {
        "temp": f"{temp}°C",
        "feels": f"{feels}°C",
        "desc": desc,
        "city": geo.get("city") or "Локальный прогноз",
        "humidity": f"{hum}%",
        "wind": f"{wind} км/ч",
        "sunrise": sunrise,
        "sunset": sunset,
        "forecast": forecast,
    }


def fetch_wttr():
    d = fetch_json("https://wttr.in/?format=j1&lang=ru", timeout=7.0)
    cc = (d.get("current_condition") or [{}])[0]
    area = (d.get("nearest_area") or [{}])[0]
    temp = cc.get("temp_C", "")
    if temp == "":
        return None
    city = ((area.get("areaName") or [{}])[0]).get("value", "")
    desc_ru = ((cc.get("lang_ru") or [{}])[0]).get("value", "")
    desc_en = ((cc.get("weatherDesc") or [{}])[0]).get("value", "")
    feels = cc.get("FeelsLikeC", "")
    hum = cc.get("humidity", "")
    wind = cc.get("windspeedKmph", "")
    w_days = d.get("weather") or []
    astro = ((w_days[0].get("astronomy") or [{}])[0]) if w_days else {}
    forecast = []
    for idx, wd in enumerate(w_days[:3]):
        h_list = wd.get("hourly") or []
        mid = h_list[len(h_list) // 2] if h_list else {}
        wdesc = ((mid.get("lang_ru") or [{}])[0]).get("value", "") or ((mid.get("weatherDesc") or [{}])[0]).get("value", "")
        forecast.append({
            "date": "Сегодня" if idx == 0 else ("Завтра" if idx == 1 else wd.get("date", "")[5:]),
            "min": (wd.get("mintempC", "") + "°") if wd.get("mintempC", "") != "" else "",
            "max": (wd.get("maxtempC", "") + "°") if wd.get("maxtempC", "") != "" else "",
            "desc": wdesc,
        })
    return {
        "temp": f"{temp}°C",
        "feels": f"{feels}°C" if feels != "" else "",
        "desc": desc_ru or desc_en,
        "city": city,
        "humidity": f"{hum}%" if hum != "" else "",
        "wind": f"{wind} км/ч" if wind != "" else "",
        "sunrise": astro.get("sunrise", ""),
        "sunset": astro.get("sunset", ""),
        "forecast": forecast,
    }


def main():
    result = None
    try:
        result = fetch_open_meteo()
    except Exception:
        result = None

    if not result:
        try:
            result = fetch_wttr()
        except Exception:
            result = None

    if result and result.get("temp"):
        try:
            with open(WEATHER_CACHE, "w", encoding="utf-8") as f:
                json.dump(result, f, ensure_ascii=False)
        except Exception:
            pass
        print(json.dumps(result, ensure_ascii=False))
        return 0

    try:
        if os.path.isfile(WEATHER_CACHE):
            cached = json.load(open(WEATHER_CACHE, encoding="utf-8"))
            if cached.get("temp"):
                print(json.dumps(cached, ensure_ascii=False))
                return 0
    except Exception:
        pass

    print("{}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
