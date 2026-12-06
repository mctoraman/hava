set -euo pipefail

PARTI=27
mapfile -t SATIR < <(grep -E '^[0-9]{2} ' .github/workflows/iller.txt)

CUR="temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,wind_gusts_10m,wind_direction_10m,surface_pressure,precipitation"
DAY="weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,precipitation_probability_max,wind_speed_10m_max,uv_index_max,sunrise,sunset"
HOUR="temperature_2m,weather_code,precipitation_probability"

JQ='
(if type=="array" then .[$i] else . end) as $o
| {
  il: $il,
  guncelleme: (now|todate),
  guncellemeTR: ((now + 10800) | floor | todate | sub("Z$"; "+03:00")),
  simdi: {
    sicaklik:   $o.current.temperature_2m,
    kod:        $o.current.weather_code,
    hissedilen: $o.current.apparent_temperature,
    nem:        $o.current.relative_humidity_2m,
    ruzgar:     $o.current.wind_speed_10m,
    ruzgarHamle:$o.current.wind_gusts_10m,
    ruzgarYonu: $o.current.wind_direction_10m,
    basinc:     $o.current.surface_pressure,
    yagis:      $o.current.precipitation
  },
  gunler: [range(0;7) as $d | {
    tarih: $o.daily.time[$d],
    kod:   $o.daily.weather_code[$d],
    max:   $o.daily.temperature_2m_max[$d],
    min:   $o.daily.temperature_2m_min[$d],
    yagis: $o.daily.precipitation_sum[$d],
    yagisOlasilik: $o.daily.precipitation_probability_max[$d],
    ruzgarMax: $o.daily.wind_speed_10m_max[$d],
    uv:    $o.daily.uv_index_max[$d],
    gunDogumu: $o.daily.sunrise[$d],
    gunBatimi: $o.daily.sunset[$d]
  }],
  saatlik: ([range(0; ($o.hourly.time|length)) as $h
    | select($o.hourly.time[$h][0:13] >= $o.current.time[0:13])
    | { saat: $o.hourly.time[$h],
        sicaklik: $o.hourly.temperature_2m[$h],
        kod: $o.hourly.weather_code[$h],
        yagisOlasilik: $o.hourly.precipitation_probability[$h] }] | .[0:24])
}'

TAMAM=0; HATA=0

for ((b=0; b<${#SATIR[@]}; b+=PARTI)); do
  kodlar=(); lat=""; lon=""
  for s in "${SATIR[@]:b:PARTI}"; do
    read -r k a o <<< "$s"
    kodlar+=("$k"); lat+="${lat:+,}$a"; lon+="${lon:+,}$o"
  done

  if ! curl -fsS --retry 3 --retry-delay 10 \
    "https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=${CUR}&daily=${DAY}&hourly=${HOUR}&temperature_unit=celsius&timezone=Europe%2FIstanbul&forecast_days=7" \
    -o raw.json; then
    echo "Parti alinamadi: $b"; HATA=$((HATA+${#kodlar[@]})); continue
  fi

  for i in "${!kodlar[@]}"; do
    k="${kodlar[$i]}"
    if jq --arg il "$k" --argjson i "$i" "$JQ" raw.json > "$k.tmp" \
       && jq -e '(.simdi.sicaklik|type)=="number" and (.simdi.kod|type)=="number" and (.gunler|length)==7 and (.saatlik|length)>0' "$k.tmp" > /dev/null; then
      mv "$k.tmp" "$k.json"; TAMAM=$((TAMAM+1))
    else
      echo "Gecersiz veri: $k"; rm -f "$k.tmp"; HATA=$((HATA+1))
    fi
  done
done

rm -f raw.json
echo "Yazilan: $TAMAM, hatali: $HATA"
[ "$TAMAM" -gt 0 ] || exit 1

cp 01.json hava.json      # eski adres bozulmasin

git config user.name "hava-bot"
git config user.email "hava-bot@users.noreply.github.com"
git add [0-9][0-9].json hava.json
git diff --cached --quiet || (git commit -m "hava guncelle" && git pull --rebase -q && git push)
