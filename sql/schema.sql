-- ====================================================================
-- SCHEMA.SQL: База данных диспетчеризации и ремонтов лифтового парка
-- На основе реальных таблиц учета (Таблицы №1, №2, №3, №4)
-- ====================================================================

-- Учебный скрипт: повторный запуск удаляет существующие таблицы проекта и их данные
DROP TABLE IF EXISTS repair_specification_items CASCADE;
DROP TABLE IF EXISTS repair_specifications CASCADE;
DROP TABLE IF EXISTS dispatch_events CASCADE;
DROP TABLE IF EXISTS price_items CASCADE;
DROP TABLE IF EXISTS dict_document_statuses CASCADE;
DROP TABLE IF EXISTS dict_error_codes CASCADE;
DROP TABLE IF EXISTS dict_issue_types CASCADE;
DROP TABLE IF EXISTS elevators CASCADE;


-- ====================================================================
-- СПРАВОЧНИКИ
-- ====================================================================

-- Справочник типовых событий/неисправностей (Таблица №2)
CREATE TABLE dict_issue_types (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL UNIQUE -- 'Застревание', 'Не открываются двери', 'Шум' и т.д.
);

-- Справочник кодов ошибок станций управления лифтами (Таблица №2)
CREATE TABLE dict_error_codes (
    id SERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,  -- 'DTO', 'ESB', 'NAV', 'DTC', 'DCP', 'HAD', 'DBF'
    description TEXT                  -- Расшифровка ошибки
);

-- Справочник 15 статусов жизненного цикла документов (Таблица №4)
CREATE TABLE dict_document_statuses (
    id SERIAL PRIMARY KEY,
    status_name VARCHAR(150) NOT NULL UNIQUE,
    step_order INT                    -- Порядковый номер этапа согласования
);

-- Каталог запчастей и работ с ценообразованием (Таблица №4)
CREATE TABLE price_items (
    id SERIAL PRIMARY KEY,
    item_name VARCHAR(255) NOT NULL UNIQUE, -- ПРАЙС (номенклатура)
    purchase_price NUMERIC(12, 2) NOT NULL, -- Закуп у поставщиков / трудозатраты
    selling_price NUMERIC(12, 2) NOT NULL,  -- Продажа (по формуле маржи)
    brand VARCHAR(100),                     -- Марка запчасти (OTIS, Fermator и т.д.)
    notes TEXT                              -- Примечания (доп 50, собака и др.)
);


-- ====================================================================
-- ОСНОВНЫЕ ТАБЛИЦЫ
-- ====================================================================

-- Таблица №1: Паспортный реестр лифтового парка
CREATE TABLE elevators (
    id INT PRIMARY KEY,                       -- № п/п лифта (1..282+)
    address_key VARCHAR(255) NOT NULL UNIQUE, -- Бизнес-ключ: адрес, подъезд, '+' (для г/п 1000 кг)
    complex_name VARCHAR(150) NOT NULL,       -- ЖК
    ukm_sector INT,                           -- Участок УКМ от заказчика
    
    -- Диспетчеризация и связь
    lb_identifier VARCHAR(50),                -- Идентификатор ЛБ 7.2
    lb_slot_number VARCHAR(50),               -- Слот / Номер ЛБ (напр. 21/28)
    connection_comment TEXT,                  -- Комментарии по связи (писк при вызове, не работает ггс)
    
    -- Технические характеристики
    elevator_type VARCHAR(50),                -- Тип лифта (пассажирский / грузопассажирский)
    capacity_kg INT,                          -- Грузоподъемность, кг (400, 1000)
    capacity_persons INT,                     -- Вместимость, чел (от 5 до 13)
    stops_count INT,                          -- Количество остановок
    manufacturer VARCHAR(150),                -- Завод-изготовитель (ОТИС, SIGMA, Тиссен и т.д.)
    model VARCHAR(100),                       -- Модель по паспорту (OTIS 1000R, IRIS1 и др.)
    model_extra TEXT,                         -- Доп. инфо по модификации
    factory_number VARCHAR(100),              -- Заводской номер
    reg_number VARCHAR(100),                  -- Учетный номер Ростехнадзора
    commissioning_year INT,                   -- Год ввода в эксплуатацию (для табличек)
    
    -- Регламент ТОсв
    next_inspection_date DATE,                -- Дата следующего ТОсв
    inspection_notes TEXT,                    -- Замечания эксперта по результатам ТОсв
    inspection_execution TEXT,                -- Исполнение замечаний механиками
    
    -- Геоданные
    coordinates VARCHAR(100)                  -- Координаты [lat, lon] для карт в DataLens
);

-- Таблица №2: Журнал диспетчерских заявок и аварийных вызовов
CREATE TABLE dispatch_events (
    id SERIAL PRIMARY KEY,
    event_date DATE NOT NULL,
    elevator_id INT NOT NULL REFERENCES elevators(id) ON DELETE CASCADE,
    issue_type_id INT NOT NULL REFERENCES dict_issue_types(id),
    error_code_id INT REFERENCES dict_error_codes(id),
    caller_details TEXT,                      -- Уточняющая информация (цитата заявителя)
    resolution TEXT                           -- Итог устранения (NULL / пусто = заявка «висит»)
);

-- Таблица №3 (шапка): Комплекты документов по ремонтам
CREATE TABLE repair_specifications (
    id SERIAL PRIMARY KEY,
    spec_number INT NOT NULL UNIQUE,          -- Порядковый номер спецификации (Спека)
    elevator_id INT NOT NULL REFERENCES elevators(id),
    inspection_act_date DATE,                 -- Дата акта осмотра
    calculation_date DATE,                    -- Дата калькуляции (=РАБДЕНЬ(акт; 1))
    spec_date DATE,                           -- Дата спеки (после согласования Советом дома)
    document_status_id INT NOT NULL REFERENCES dict_document_statuses(id),
    is_prepayment BOOLEAN DEFAULT FALSE,      -- Признак: предоплата или постоплата
    total_customer_cost NUMERIC(12, 2),       -- Общая сумма продажи
    total_purchase_cost NUMERIC(12, 2)        -- Общая сумма закупки
);

-- Таблица №3 (табличная часть): Строки сметы и калькуляции к спецификации
CREATE TABLE repair_specification_items (
    id SERIAL PRIMARY KEY,
    spec_id INT NOT NULL REFERENCES repair_specifications(id) ON DELETE CASCADE,
    price_item_id INT NOT NULL REFERENCES price_items(id),
    quantity NUMERIC(10, 2) NOT NULL DEFAULT 1,
    unit_price NUMERIC(12, 2) NOT NULL,       -- Стоимость продажи за ед.
    total_price NUMERIC(12, 2) NOT NULL,      -- Сумма продажи (Кол-во * Стоимость)
    unit_cost NUMERIC(12, 2) NOT NULL,        -- Закупка за ед.
    total_cost NUMERIC(12, 2) NOT NULL        -- Сумма закупки (Кол-во * Закуп)
);


-- ====================================================================
-- ИНДЕКСЫ
-- ====================================================================

CREATE INDEX idx_elevators_address ON elevators(address_key);
CREATE INDEX idx_dispatch_elevator_date ON dispatch_events(elevator_id, event_date);
CREATE INDEX idx_dispatch_unresolved ON dispatch_events(resolution) WHERE resolution IS NULL;
CREATE INDEX idx_repair_specs_elevator ON repair_specifications(elevator_id);
CREATE INDEX idx_repair_specs_status ON repair_specifications(document_status_id);
CREATE INDEX idx_repair_items_spec ON repair_specification_items(spec_id);
