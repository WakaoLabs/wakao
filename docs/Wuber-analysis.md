# Wuber를 처음 보는 사람을 위한 WAKAO T 설계 노트

**기준** [Wuber 2.9.20 · 00796be](https://github.com/WuberAddon/wuber/tree/00796be2e72a68c147503746da531d69080d6131) · Interface 16001 · 2026-12-26

**권장 방향** 목적지 검색, 예약 확정, 대기 순번, 거래 기록에 집중한다. 한국어 채팅에서 주문 후보를 찾아주되 기사가 확인하기 전에는 손님으로 등록하지 않는다. 아래의 예시 화면과 정책은 Wakao 제안이며 실제 Wuber 화면과 구분한다.

## 1. 한 건을 처음부터 따라가기

혈투의 전장 앞에 흑마법사와 소환 의식을 도울 두 사람이 있고 승객은 오그리마에 있다고 가정한다. 예시 요금은 3골드다. 흑마법사는 **자신이 있는 곳으로** 승객을 불러온다. 목적지에 영업 팀이 없으면 즉시 소환될 수 없다.

| 순간 | 승객이 하는 일 | 기사 팀이 하는 일 | 애드온이 맡는 일 |
|---|---|---|---|
| 영업 준비 | 아직 할 일이 없다 | 목적지에서 팀 구성, 초대 권한, 가격을 확인하고 영업한다 | 준비 상태를 점검하고 영업 정보를 전파한다 |
| 발견 | /wuber에서 기사와 목적지, 가격을 비교한다 | 도우미와 현장에 대기한다 | 최근에 응답한 기사를 모으고 이동 대안과 비교한다 |
| 예약 | 원하는 기사와 가격을 확인하고 요청한다 | 영업 가능 여부에 따라 요청을 받거나 거절한다 | 요청과 승인을 따로 추적한다. 순번은 기사가 알려 준 값이다 |
| 초대 | 예약한 팀의 초대를 수락한다. 설정에 따라 자동 수락도 가능하다 | 파티 자리를 확인하고 초대한다 | 낯선 초대와 예약 건을 구분한다 |
| 소환 | 소환 제안을 확인하고 이동한다 | 흑마법사가 시전하고 도우미 두 명이 의식에 참여한다 | 진행 상황과 다음 행동을 안내하고 도착을 추적한다 |
| 거래 | 상대를 확인하고 직접 3골드를 입력해 거래한다 | 수령액을 확인하고 거래한다 | 거래 상대와 금액, 완료·실패 이벤트를 대조한다 |
| 종료 | 이용 내역을 확인하고 평가할 수 있다 | 미수금 또는 완료를 확인하고 다음 손님을 처리한다 | 승객 기록과 기사 장부를 각자 저장한다 |

Wuber가 없는 사람에게도 채팅으로 응대할 수 있다. 양쪽 모두 설치했을 때 가능한 순번 동기화나 평가를 일반 귓속말 이용자에게 보장할 수는 없다. 마법사의 도시 차원문 판매와 흑마법사의 소환 의식은 구분한다. 코드의 portal이라는 이름만으로 마법사 이동 서비스가 구현됐다고 판단하면 안 된다.

## 2. 실제 코드가 연결되는 순서

경로는 [Wuber 소스 폴더](https://github.com/WuberAddon/wuber/tree/00796be2e72a68c147503746da531d69080d6131/Wuber) 기준이다. [전체 파일 색인](Wuber-index.md)에서 함수와 이벤트를 검색할 수 있다.

### 실행과 저장

[Wuber.toc](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Wuber.toc)로 로드 순서를 정한다. [Core/Runtime.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Core/Runtime.lua#L917)는 ADDON_LOADED 때 저장 데이터를 초기화하고 PLAYER_LOGIN 때 모듈 검사와 로그인 처리를 진행한다. [Core/Base.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Core/Base.lua#L1119)의 WuberDB는 계정 단위 저장소다. 그 안에서도 캐릭터별 상태를 분리한다. 현재 화면, 네트워크상 최근 접촉, 세션 매출과 장기 장부의 수명이 다르다. 새로고침 때 진행 중 예약과 큐를 복원하는 경로도 있다.

### 기사 발견과 예약

1. [Net/ChannelSlots.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/ChannelSlots.lua), [Net/Discovery.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Discovery.lua), [Net/GroupRoute.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/GroupRoute.lua)가 채널, 귓속말, 설정에 따른 길드·파티·공격대 경로로 기사 후보를 찾는다. Q는 조회, D는 기사 정보, K는 다른 유저가 알고 있는 기사 정보, X는 영업 종료에 쓰인다. 중앙 서버가 모든 기사를 보장하는 구조가 아니다.
2. 같은 목적지 기사끼리 정보를 확인하는 Rings도 있다. 일부 파일 주석에는 꺼져 있다고 쓰였지만 실제 [Core/Base.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Core/Base.lua#L188)의 스위치는 true다. [Net/Inbox.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Inbox.lua#L144)는 수신 경로에서 필터를 적용한다. [Net/GroupFinder.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/GroupFinder.lua#L37)는 false다. 파일 존재와 활성 기능을 구분해야 한다.
3. [Net/DriverList.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/DriverList.lua)는 가격과 준비 상태 등으로 후보를 정렬한다. [Net/Heard.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Heard.lua)는 공개 채팅에서 본 광고를 별도 임시 목록으로 다룬다. 채팅 광고를 실제 접속 확인된 기사로 취급하지 않는다.
4. [Net/Rides.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Rides.lua#L521)는 사라진 기사, 자기 자신, 진행 중인 다른 예약, 휴업, 이미 도착한 목적지, 다른 파티 소속 등을 검사한다. R 요청을 받은 [Drive/Net.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Net.lua#L738)는 차단, 영업, 팀 준비와 초대 가능 여부를 확인한다. [Net/Requests.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Requests.lua#L314)는 A 승인, N 거절, P 순번, S 진행 단계를 보낸다. 승객은 C로 취소한다.
5. [Net/Base.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Base.lua#L77)의 기본값은 무응답 8초 후 재전송, 요청 40초 후 만료, 순번 통보 후 기사 소식이 없으면 150초 대기다. 영업 신호 기본 간격은 60초에 ±10초, 기사 정보 유효 시간은 150초다. 실제 송신은 혼잡도와 경로에 따라 달라진다. **150초는 소환 예상 시간이 아니다.**

### 두 화면의 상태는 다르다

- [승객](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Base.lua#L201) 요청 → 승인 → 초대 → 합류 → 시전 → 소환 제안 → 도착 → 결제 → 종료
- [기사](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Queue.lua#L68) 문의 후보 → 대기 → 초대 → 합류 → 시전 → 대기 → 도착 → 수금 → 종료

두 경로는 대표적인 순서다. 무료 운행이나 도중 취소에서는 단계가 생략된다. 기사는 여러 명을 동시에 다루고 승객은 한 건을 추적한다. 도착했다고 자동으로 수금 처리하면 미수금이 사라진다.

[Drive/Ready.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Ready.lua#L341)와 [Service.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Service.lua#L260)가 준비 상태를 판단한다. [Plan.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Plan.lua#L905)가 다음 행동을 고르고 [Button.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Button.lua#L1412)가 보호된 버튼을 구성한다. [Cast.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Cast.lua)는 실제 시전과 진행을 감시한다. 원버튼의 가치가 가장 큰 순간은 다음 손님이 여러 명일 때다. 버튼을 누르기 전 대상 이름과 수행할 행동이 바뀌지 않는지 확인해야 한다.

### 거래·매출·평판

- [Drive/Trade.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Trade.lua#L219)는 받은 금액에서 돌려준 금액을 빼고 실패·중복 처리를 막는다. 거래창 종료만으로 매출을 기록하지 않는다. 완료 알림이 없더라도 양측 동의 후 창이 닫힌 경우 1초 뒤 실패 신호를 확인하는 보완 경로가 있다. 일부 금액만 냈을 때는 잔액을 구분한다.
- [Drive/Log.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Log.lua#L1388)의 요일·시간대 통계는 영업한 분을 분모로 사용한다. 해당 구간의 누적 영업 시간이 30분 미만이면 시급을 표시하지 않는다. 소환 속도는 [최근 최대 20건 중 3건 이상일 때 중앙값](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Log.lua#L855)을 쓴다. 이전 설명에서 평균이라고 표현한 부분을 정정한다.
- [승객의 별점 전송](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Rides.lua#L742)은 도착 이후 결제 또는 미납이 아닌 종료 상태에서 가능하다. [기사 측](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Requests.lua#L448)은 운행 ID와 발신자, 도착·종료 상태 등을 대조한다. [기사 장부](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Log.lua#L298)는 최근 50개 기록에서 중복 ID를 검사하고 평가를 최대 500개 보관한다.
- **별점과 등급은 별개다.** RatingSummary의 호출처는 [기사 수익 화면](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/UI/Driver/Earnings.lua#L1046)이다. [Drive/Rank.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Rank.lua)는 승객 애드온의 도착 보고를 바탕으로 팀원을 제외하고 같은 승객은 하루 한 번만 집계한다. 이 카운트가 기사 정보에 실린다. 승객 목록에서 서버가 보증하는 별점 순위를 제공한다는 근거는 없다.

## 3. 한국 서버에서 무엇을 다르게 할까

Wuber에는 이미 [한국어 번역](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Locales/koKR.lua), 한국어 폰트 처리, [지역명 앞글자 인식](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Core/Places.lua#L647)이 있다. 번역 지원과 실제 거래 채팅 의도 분류는 별도 문제다.

**직접 실험** · Wuber 모의 클라이언트에 koKR, WARLOCK, Orgrimmar를 설정하고 15초 진행한 뒤 기본 설정에서 [Drive.PublicWant](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Drive/Places.lua#L828)를 호출했다. match는 현재 목적지의 구매 요청으로 일치, nil은 이 함수에서 구매 요청으로 채택하지 않았다는 뜻이다.

| 입력 예시 | Wuber 결과 | WAKAO T에서 권하는 처리 |
|---|---|---|
| wtb summon to org, pst me | match | 구매 후보 |
| WTS summons to org, whisper me | nil | 판매 광고 제외 |
| 오그리마 소환 삽니다 / 오그 솬 구해요 / 오그리마 소환 부탁드립니다 | 각각 nil | 같은 목적지의 구매 후보 3종 |
| 오그리마 소환 가능하신 분? | nil | 가능 여부 문의로 표시 |
| 오그 소환 가격 얼마인가요? | nil | 가격 안내 제안만 표시 |
| 오그 소환 3골 팝니다 / 오그리마 소환 취소할게요 | 각각 nil | 광고 제외 / 기존 예약 확인 후 취소 |
| 혈장 솬 ㅅㅅ | nil | 오그리마 기사의 자동 접수 대상에서 제외 |

입력은 설명을 위해 만든 표본이다. 모든 한국어 채팅, 사용자 지정 키워드, 개인 귓속말 또는 실제 서버에서의 동작을 대표하지 않는다. 한국어 8개 전부를 오탐이나 누락으로 세면 안 된다.

### 첫 화면 제안

> **어디로 가세요?**　[ 혈장 ]

> 혈투의 전장　·　정문　·　3골드　·　내 앞 2명

> 12초 전 기사 응답　　[요금 확인 후 요청]

> 다른 파티에 속해 있습니다. 초대를 받기 전에 현재 파티를 확인하세요.

예시 화면의 인원과 가격은 가상이다. 목적지의 세부 위치는 기사에게 직접 입력받는다. 기사 수가 적은 초기에는 빈 지도보다 검색 결과와 다음 행동을 먼저 보여준다.

| 상황 | 승객에게 보일 문구 예시 | 구현 원칙 |
|---|---|---|
| 아무도 응답하지 않음 | 아직 응답한 기사가 없어요. [다시 찾기] [귓속말 문구 복사] | 영업 중인 사람이 없다고 단정하지 않는다 |
| 응답 지연 | 기사에게 요청을 보냈어요. 아직 예약은 확정되지 않았어요. | 중복 클릭은 같은 요청으로 처리한다 |
| 순번만 파악 | 내 앞 2명 · 방금 갱신 | 근거 없는 예상 분 단위 시간은 표시하지 않는다 |
| 늦게 도착한 승인 | 방금 취소한 요청이에요. | 종료된 요청은 다시 활성화하지 않는다 |
| 금액 부족 | 약속 3골드 · 수령 2골드 · 남은 금액 1골드 | 도착 상태와 결제 상태를 따로 기록한다 |

기사 화면은 **문의 후보 / 확정 대기열 / 정산 확인**으로 나눈다. 예를 들어 한 고객이 채팅과 애드온 양쪽에서 같은 요청을 보내면 한 행에 두 출처를 표시한다. 이름은 서버까지 구분하고 목적지가 다르면 기사에게 재확인한다. 첫 버전의 대외 메시지 전송·초대는 직접 확인 후 진행한다.

### 평점 조작과 사생활

내가 남긴 평가와 이용 이력을 내 PC에 보관한다. 기사가 보낸 자체 평균은 검색 순위에 반영하지 않는다. 최근 응답 여부와 요금, 대기 순번, 내 재이용 여부를 먼저 보여준다. 승객과 기사 양쪽에 운행 ID를 남기고 같은 운행의 평가를 중복 반영하지 않는다. 이 방식도 여러 계정 간 담합이나 로컬 파일 변경까지 막을 수는 없다. 공용 순위는 검증 근거가 생길 때까지 보류한다. 공개 채팅 원문은 장기 보관하지 않고 수익 통계는 기사 본인에게만 보여준다.

## 4. 개발 범위와 선택지

| 선택지 | 얻는 것 | 대가와 판단 |
|---|---|---|
| 독립 실행형 Wakao | 한국어 주문 흐름과 데이터 정책을 직접 결정한다 | 양쪽 설치자가 적을 때 발견이 어렵다. 채팅 후보와 수동 등록으로 보완한다. 권장안 |
| Wuber 선택 연동 | [WuberAPI.SetDriver](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Net/Provider.lua#L43)로 별도 기사 모듈을 연결할 여지가 있다 | 같은 클라이언트에 Wuber가 있어야 하며 등록 중에는 Wuber 기본 기사 기능이 꺼진다. 승객 전체 호환이나 독립 접속을 보장하지 않는다. 별도 실험 대상으로 둔다 |
| Wuber 코드를 직접 수정 | 기존 기능을 활용할 수 있다 | [NOTICE](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/NOTICE)는 현재 코드를 GPL-3.0-only로 표기한다. 로고·워드마크·음원·폰트는 조건이 다르다. [제3자 자료](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/docs/THIRD-PARTY.md)도 구분한다. 이번에는 코드를 옮기지 않았다 |

### 첫 시험판의 완료 기준

1. **로컬 실행** · Wakao 한 개만 설치하고 /wakao로 창을 열고 닫는다. 새로고침 후 설정은 남고 만료된 기사 정보는 사라져야 한다.
2. **발견 실험** · 서로 파티가 아닌 두 계정으로 같은 지역과 다른 지역, 확인 가능한 경우 다른 레이어에서 각각 10회씩 측정한다. 첫 기사 표시 시간, 요청 성공 수, 중복 행 수를 기록한다. 연결 경로가 없는 경우를 따로 표시한다. 채널 가입 실패가 기존 채널을 밀어내면 안 된다.
3. **한국어 주문** · 오그·오그리마, 혈장·혈투의 전장 같은 별칭을 목적지 코드에 연결한다. 위 표의 문장과 파티 모집, 판매 광고, 취소, 중복 메시지를 회귀 테스트로 고정한다. 문의만으로 초대나 자동 귓속말을 보내지 않는다.
4. **실제 소환** · 흑마법사 1명, 도우미 2명, 승객 1명으로 확인한다. 도우미 이탈, 초대 거절, 전투 진입, 요청 직후 취소, 재접속을 각각 재현한다. 전투나 대상 변경 시 잘못된 사람을 소환하지 않도록 동작을 중지하고 이유를 표시한다.
5. **정산** · 정상 거래, 거래 취소, 부분 지급, 중복 완료 알림, 다른 상대와의 거래를 검증한다. 취소 건은 매출 0, 2골드와 1골드 분할 수령은 매출 3골드에 운행 1건이다.

첫 개발 단위는 **기사 한 명이 올린 목적지를 다른 클라이언트가 보고 예약하고, 기사가 수락한 뒤 취소하면 양쪽에서 한 번만 사라지는 것**이다. 이 흐름이 확인된 뒤 시전과 정산을 붙인다.

와팡이츠는 [Eats/Handover.lua](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/Wuber/Eats/Handover.lua)가 거래 상대와 전달 물품을 확인하는 방식을 참고한다. 와몽은 재료 제공자와 수수료 합의가 필요하다. 세 서비스가 고객 식별과 알림은 공유해도 완료 조건은 분리한다. 지도·항로, 팀 수익 분배, 실적 칭호, 수집 콘텐츠, 이펙트는 첫 시험판에서 보류하는 제안이다.

## 5. 검토 범위와 검증 기록

저장소 추적 파일 4,421개를 목록화하고 실제 애드온 폴더의 Lua 전부를 TOC와 대조했다. 211개가 모두 한 번씩 등록되어 있고 211,946줄 전체를 Lua 5.1로 구문 검사했다. 행 수는 주석과 번역 포함이다. 전체 모듈의 역할·명시된 참조·이벤트·함수를 추출하고 예약과 기사 운영 경로를 집중해서 읽었다. 모든 줄의 의미를 수동 검증하거나 보조 웹사이트와 제작 도구를 감사한 것은 아니다.

| 영역 | 파일 | 줄 | 핵심 역할 |
|---|---:|---:|---|
| Core | 14 | 7,931 | 실행·저장·언어·이동 시간 |
| Net | 42 | 32,546 | 기사 발견·예약·전송량 제어·중계 |
| Drive | 31 | 28,223 | 팀·초대·대기열·시전·거래·장부 |
| UI | 76 | 70,091 | 승객·기사·지도·설정·음식·수집 화면 |
| Locales | 9 | 48,015 | 한국어 등 번역 |
| Theme / FX | 16 / 6 | 8,423 / 11,879 | 화면 구성, 테마와 효과 |
| Eats / Stow | 11 / 6 | 3,833 / 1,005 | 음식 주문과 수집 콘텐츠 |

**모의 검증** · Windows, Lupa 2.9의 Lua 5.1과 원본 [테스트 환경](https://github.com/WuberAddon/wuber/blob/00796be2e72a68c147503746da531d69080d6131/tests/harness.lua)을 사용했다. 전체 14,626개 등록 항목 중 일부를 선별했다.

- rating 문자열 필터 50개 통과. 별점 외에 해당 문자열이 들어간 다른 테스트도 포함된다.
- 동작 표본 71개 통과, 1개 실행 환경 오류. Windows에서 ls를 찾지 못해 전투 중 모드 전환 테스트가 중단됐다. 해당 재현 파일 2개를 각각 별도 프로세스로 실행해 모두 통과했다. 원래 테스트 자체를 통과로 바꾸지 않았다.
- 추가 5개 통과. TOC 파싱, 다른 채널에서 귓속말로 기사 발견, 3창 소환·거래, 소환 단계, 재예약을 확인했다.
- 위 실행에서 이름 기준 **126개 통과, 1개 환경 오류, 7개 보류**다. 보류는 서버명 미확인 2건, 구버전 상호 운용 2건, UI 입력·표시 2건, 채널 제한 1건이다. 테스트 목록은 코드 색인에 포함했다.
- 실서버 접속, 다른 레이어 전달률, 실거래와 전투 보호 동작은 미검증이다. 위 결과는 Wuber에 관한 것이며 Wakao의 구현 또는 합격 결과가 아니다.
