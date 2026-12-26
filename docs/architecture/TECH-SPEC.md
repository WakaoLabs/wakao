# 기술 명세서

## 개발 환경

- 대상은 WoW Forever 한국어 클라이언트다. Lua 5.1 호환 문법과 WoW Frame API를 우선 검토하고, 실제 빌드에서 인터페이스 번호와 API 지원 여부를 확인한다.
- 첫 실험은 외부 라이브러리 없이 구성한다. 추가 의존성은 도입 이유와 배포 조건을 기록한다.
- 개발용 설치본과 배포용 설치본을 분리한다. 기능 브랜치에서 구문 검사와 상태 전이 테스트를 거치고 main에 통합한다.
- 배포 ZIP은 Wakao 폴더 아래에 TOC와 실행에 필요한 파일만 포함한다. 개발 문서, 테스트, 개인 설정은 제외한다.

## 예약 상태

```mermaid
stateDiagram-v2
    [*] --> REQUESTED
    REQUESTED --> ACCEPTED
    REQUESTED --> DECLINED
    REQUESTED --> EXPIRED
    REQUESTED --> CANCELLED
    ACCEPTED --> CANCELLED
    ACCEPTED --> INVITED
    INVITED --> CANCELLED
    INVITED --> JOINED
    JOINED --> SUMMONING
    SUMMONING --> JOINED : 시전 중단
    SUMMONING --> ARRIVED
    ARRIVED --> COMPLETED : 정산 확인
    COMPLETED --> [*]
```

| 구간 | 확인할 조건 | 복구 방식 |
| --- | --- | --- |
| 요청~수락 | 예약 ID와 응답 기사가 일치한다 | 무응답 시 만료 처리 후 새 요청을 허용한다 |
| 수락~합류 | 초대와 실제 파티 합류를 따로 확인한다 | 초대 실패 시 기존 순번을 보존하고 재초대 여부를 묻는다 |
| 합류~도착 | 시전, 시전 중단, 도착을 구분한다 | 불확실하면 진행을 멈추고 대상과 상태를 다시 확인한다 |
| 도착~완료 | 예약 당시 요금과 확인된 수령액을 비교한다 | 미확인 거래는 정산 대기로 남긴다 |

결제는 별도 필드로 미결제, 부분 지급, 전액 지급, 무료를 관리한다. 취소·거절·만료·완료된 예약은 늦은 응답으로 되살리지 않는다. 새 예약에는 새 ID를 쓴다.
