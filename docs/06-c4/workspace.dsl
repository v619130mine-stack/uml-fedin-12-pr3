workspace "Сервис каршеринга" "Учебная модель C4" {

  model {
    user = person "Пользователь" "Ищет, бронирует и арендует автомобили"
    admin = person "Администратор" "Управляет автопарком, обрабатывает спорные штрафы"

    pay = softwareSystem "Платёжный шлюз" "Холд, списание и возврат средств" {
      tags "External"
    }
    telem = softwareSystem "Телематика автомобиля" "GPS, замок, датчики и состояние автомобиля" {
      tags "External"
    }
    push = softwareSystem "Сервис уведомлений" "Доставка push/SMS о брони, аренде, штрафах и инцидентах" {
      tags "External"
    }

    carsharing = softwareSystem "Сервис каршеринга" "Поминутная аренда автомобилей" {
      mobile = container "Мобильное приложение" "Карта, бронь, открытие авто, завершение аренды и история" "Flutter / React Native"
      adminUi = container "Админ-панель" "Управление автопарком, просмотр штрафов и инцидентов" "React"
      api = container "Backend API" "Бизнес-логика бронирования, аренды, тарификации и штрафов" "Kotlin / Spring Boot" {
        bookingCtrl = component "BookingController" "REST: бронь и отмена брони" "Spring MVC"
        rentalCtrl = component "RentalController" "REST: старт и завершение аренды" "Spring MVC"
        fleetCtrl = component "FleetController" "REST: автопарк и статусы автомобилей" "Spring MVC"
        bookingSvc = component "BookingService" "Создание/отмена брони, проверка платёжеспособности" "Kotlin"
        rentalSvc = component "RentalService" "Старт/завершение аренды, стоимость и штрафы" "Kotlin"
        geoSvc = component "GeoZoneService" "Проверка зоны завершения" "Kotlin"
        tariffSvc = component "TariffService" "Тарификация по минутам" "Kotlin"
        eventPub = component "EventPublisher" "Публикация доменных событий" "Kotlin"
        repos = component "JPA Repositories" "Доступ к данным" "Spring Data JPA"
      }
      worker = container "Фоновый обработчик" "Истечение броней, повторные проверки телематики и доставка уведомлений" "Kotlin"
      db = container "Основная БД" "Пользователи, автомобили, брони, аренды, штрафы и инциденты" "PostgreSQL" {
        tags "Database"
      }
      bus = container "Очередь событий" "BookingExpired, RentalCompleted, FineCreated, InspectionRequired" "RabbitMQ" {
        tags "Queue"
      }
    }

    user -> mobile "Пользуется" "HTTPS"
    admin -> adminUi "Пользуется" "HTTPS"
    mobile -> api "Вызывает API" "JSON/HTTPS"
    adminUi -> api "Вызывает API" "JSON/HTTPS"
    api -> db "Читает и пишет" "JDBC"
    api -> bus "Публикует события" "AMQP"
    api -> pay "Холд / списание / возврат" "HTTPS"
    api -> telem "Команды и телеметрия" "HTTPS/MQTT"
    bus -> worker "Доставляет события" "AMQP"
    worker -> db "Обновляет статусы" "JDBC"
    worker -> telem "Повторные запросы состояния" "HTTPS/MQTT"
    worker -> push "Отправляет push/SMS" "HTTPS"

    mobile -> bookingCtrl "POST /bookings" "JSON/HTTPS"
    mobile -> rentalCtrl "POST /rentals/{id}/end" "JSON/HTTPS"
    adminUi -> fleetCtrl "PATCH /cars/{id}/status" "JSON/HTTPS"
    bookingCtrl -> bookingSvc "Вызывает"
    rentalCtrl -> rentalSvc "Вызывает"
    fleetCtrl -> repos "Читает и обновляет"
    bookingSvc -> repos "Читает/пишет"
    bookingSvc -> pay "Создаёт холд" "HTTPS"
    rentalSvc -> repos "Читает/пишет аренду, штрафы и инциденты"
    rentalSvc -> geoSvc "Проверяет геозону"
    rentalSvc -> tariffSvc "Рассчитывает стоимость"
    rentalSvc -> telem "Получает координаты и закрывает авто" "HTTPS/MQTT"
    rentalSvc -> pay "Списывает оплату" "HTTPS"
    rentalSvc -> eventPub "Передаёт доменные события"
    eventPub -> bus "Публикует события" "AMQP"
    geoSvc -> repos "Читает геозоны"
    tariffSvc -> repos "Читает тарифы"
    repos -> db "Выполняет запросы" "JDBC"
  }

  views {
    systemContext carsharing "Context" {
      include *
      autolayout lr
    }
    container carsharing "Containers" {
      include *
      autolayout lr
    }
    component api "Components" {
      include *
      autolayout lr
    }
    dynamic carsharing "RentalCompletion" {
      title "Завершение аренды"

      user -> mobile "1. Нажимает «Завершить аренду»"
      mobile -> api "2. POST /rentals/{id}/end"
      api -> telem "3. Запрашивает координаты и состояние авто"
      telem -> api "4. Возвращает координаты, двери и двигатель"
      api -> db "5. Проверяет геозону и тариф"

      {
        {
          api -> telem "6. Запускает закрытие автомобиля — ветвь A"
          telem -> api "8. Возвращает результат закрытия"
        }
        {
          api -> pay "7. Инициирует списание — ветвь B"
          pay -> api "9. Возвращает результат оплаты"
        }
      }

      api -> db "10. Фиксирует аренду и подтверждённый штраф"
      api -> bus "11. Публикует доменные события"
      bus -> worker "12. Передаёт события обработчику"
      worker -> push "13. Запрашивает отправку push/SMS"

      autolayout lr
    }
    theme default
  }
}
