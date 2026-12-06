set -euo pipefail
curl -fsS --retry 3 --retry-delay 10 "https://api.open-meteo.com/v1/forecast?latitude=37.00&longitude=35.32&current=temperature_2m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min&temperature_unit=celsius&timezone=auto&forecast_days=7" -o raw.json
jq '{guncelleme:(now|todate), simdi:{sicaklik:.current.temperature_2m, kod:.current.weather_code}, gunler:[range(0;3) as $i | {tarih:.daily.time[$i], kod:.daily.weather_code[$i], max:.daily.temperature_2m_max[$i], min:.daily.temperature_2m_min[$i]}]}' raw.json > hava.json
jq -e '(.simdi.sicaklik|type)=="number" and (.gunler|length)==3' hava.json > /dev/null
rm raw.json
git config user.name "hava-bot"
git config user.email "hava-bot@users.noreply.github.com"
git add hava.json
git diff --cached --quiet || (git commit -m "hava guncelle" && git push)
