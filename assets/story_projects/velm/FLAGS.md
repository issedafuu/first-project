# Переменные и отложенные последствия

## consent

- 18 pocket → mirrorhouse · set consent=ask
- 18 trust → mirrorhouse · set consent=usual
- 19 mustard → borrow · if consent=ask
- 19 mustard → measure · if consent=usual

## cut

- 19 laptop → justbook · set cut=book
- 19 firstframe → holdframe · set cut=ask
- 19 firstframe → lastframe · set cut=window
- 20 crash → jumpshot · if cut=ask
- 20 crash → stillway · if cut=book

## duet

- 01 noise → mouth · set duet=yes
- 01 noise → glass · set duet=yes
- 01 noise → tired · set duet=no
- 25 bellfilm → duet · if duet=yes
- 25 bellfilm → alone · if duet=no

## entry

- 09 mirror → tell · set entry=open
- 09 mirror → walk · set entry=open
- 09 spill → confess · set entry=open
- 09 spill → deflect · set entry=door
- 13 piebox → invite · if entry=open
- 13 piebox → stairs · if entry=door
- 13 stairs → repaired · set entry=mended
- 18 gate → trust · if entry=open
- 18 gate → boundary · if entry=door
- 18 gate → pocket · if entry=mended

## line

- 19 hello → keyreturn · set line=phone
- 19 quiettake → goodnight · set line=coat
- 20 shift → still · set line=drive
- 20 shift → neighbour · set line=family
- 20 bin → routestay · if line=drive
- 20 bin → routego · if line=family
- 21 wish → flower · if line=drive
- 21 wish → alonephone · if line=family
- 21 wish → quiet · if line=coat
- 21 wish → gohome · if line=phone
- 21 city → cough · if line=drive
- 21 city → cough · if line=family
- 21 city → cough · if line=coat
- 21 city → shut · if line=phone
- 23 lock → breakfast · if line=drive
- 23 lock → privatebreak · if line=family
- 23 lock → unseen · if line=coat
- 23 lock → confess2 · if line=phone
- 23 walkaway → message · if line=drive
- 23 walkaway → lastsat · if line=family
- 23 walkaway → lastsat · if line=coat
- 23 walkaway → lastsat · if line=phone
- 24 parking → request · if line=drive
- 24 parking → request · if line=family
- 24 parking → request · if line=coat
- 24 parking → busbychoice · if line=phone
- 25 nextcut → cutcoat · if line=coat
- 25 nextcut → cutfamily · if line=family
- 25 nextcut → cutphone · if line=phone
- 25 nextcut → cutdrive · if line=drive

## pizza

- 08 sales → sitpizza · set pizza=stay
- 08 sales → wrappizza · set pizza=go
- 10 slice → packed · if pizza=go
- 10 slice → sat · if pizza=stay

## place

- 13 stairs → private · set place=job
- 13 repaired2 → ceiling · set place=down
- 13 invite → company · set place=up
- 13 invite → stand · set place=down
- 13 invite → private · set place=job
- 13 sis → upstairs · if place=up
- 13 sis → downstairs · if place=down
- 13 sis → atjob · if place=job

## public

- 03 repost → scrub · set public=gone
- 03 repost → leavepost · set public=kept
- 04 arrive → erasecomment · if public=gone
- 04 arrive → brotherpost · if public=kept

## room

- 03 booking → booklate · set room=late
- 03 booking → cancel · set room=gone
- 23 dessert → held · if room=late
- 23 dessert → released · if room=gone

## sat

- 24 lastsat → eveningida · set sat=ida
- 24 lastsat → grand · set sat=free
- 24 under → bath · if sat=ida
- 24 under → parking · if sat=free
- 24 ride → ding · if sat=ida
- 24 ride → doorbell · if sat=free

## stone

- 05 ring → measurestone · set stone=dad
- 05 ring → felstone · set stone=fel
- 08 mineral → tank · if stone=dad
- 08 mineral → tankfriend · if stone=fel

## time

- 22 shifts → alternate · set time=week
- 22 shifts → weekdays · set time=days
- 25 after → nextweek · if time=week
- 25 after → nextdays · if time=days

## view

- 01 wet → spot · set view=hand
- 01 wet → nose · set view=face
- 06 mittenplan → handrec · if view=hand
- 06 mittenplan → facerec · if view=face

## witness

- 18 onthelanding → yeseyes · set witness=voice
- 18 onthelanding → sky · set witness=sky
- 19 bookhome → playvoice · if witness=voice
- 19 bookhome → tellsky · if witness=sky
- 19 why → saylive · if witness=voice
- 19 why → letfelix · if witness=sky
