


##staging cleaned data table




CREATE TABLE impc.cleaned_data (
    gene_accession_id VARCHAR(50),
    gene_symbol   VARCHAR(100),
    allele_symbol  VARCHAR(50), 
    strain_name VARCHAR(100), 
    parameter_id VARCHAR(50), 
    p_value VARCHAR(50), 
    parameter_name TEXT, 
    mouse_life_stage VARCHAR(100), 
    analysis_id VARCHAR(50), 
    lacz_blood VARCHAR(100),
    lacz_brain VARCHAR(100), 
    lacz_colon VARCHAR(100), 
    lacz_eye VARCHAR(100), 
    lacz_heart VARCHAR(100), 
    lacz_kidney VARCHAR(100), 
    lacz_liver VARCHAR(100), 
    lacz_lung VARCHAR(100), 
    lacz_skeletal_muscle VARCHAR(100), 
    lacz_skin VARCHAR(100), 
    lacz_vascular_system VARCHAR(100)
);

##Loading data into mouse gene table
INSERT IGNORE INTO impc.`mouse gene` (`mouse_gene_accession_id`, `mouse_gene_symbol`)
SELECT DISTINCT 
    `gene_accession_id`, 
    NULLIF(`gene_symbol`, 'NA')
FROM impc.cleaned_data 
WHERE `gene_accession_id` IS NOT NULL 
  AND `gene_accession_id` <> 'NA';


DELETE FROM impc.`mouse genotype`;
ALTER TABLE impc.`mouse genotype` AUTO_INCREMENT = 1;



##Loading data into mouse genotype table
INSERT IGNORE INTO impc.`mouse genotype` (`mouse_gene_accession_id`, `allele_symbol`, `strain_name`)
SELECT DISTINCT
    `gene_accession_id`,
    NULLIF(`allele_symbol`, 'NA'),
    NULLIF(`strain_name`, 'NA')
FROM impc.cleaned_data
WHERE `gene_accession_id` IS NOT NULL
  AND `gene_accession_id` <> 'NA';



##Loading data into parameter table
INSERT IGNORE INTO impc.`parameter` (`parameter_stable_id`, `parameter_name`)
SELECT DISTINCT 
    `parameter_id`, 
    NULLIF(`parameter_name`, 'NA')
FROM impc.cleaned_data
WHERE `parameter_id` IS NOT NULL 
  AND `parameter_id` <> 'NA';


UPDATE impc.cleaned_data
SET parameter_id = TRIM(LEADING '_' FROM parameter_id)
WHERE parameter_id LIKE '\_%';

SELECT 
    SUM(parameter_id LIKE '\_%') AS remaining_bad_ids,
    SUM(parameter_name LIKE '\_%')      AS remaining_bad_names
FROM impc.cleaned_data;


##loading data into raw analysis table

INSERT IGNORE INTO impc.`raw analysis data` (`analysis_id`, `mouse_genotype_id`, `parameter_stable_id`, `pvalue`, `mouse_life_stage`)
SELECT
    `analysis_id`,
    `mouse_genotype_id`,
    `parameter_id`,
    `p_value`,
    `mouse_life_stage`
FROM impc.cleaned_data
JOIN impc.`mouse genotype`
  ON impc.cleaned_data.`gene_accession_id` = impc.`mouse genotype`.`mouse_gene_accession_id`
 AND impc.cleaned_data.`allele_symbol`     = impc.`mouse genotype`.`allele_symbol`
 AND impc.cleaned_data.`strain_name`       = impc.`mouse genotype`.`strain_name`;


SELECT CONCAT('WHEN ''', `tissue_name`, ''' THEN `lacz_', `tissue_name`, '`')
FROM impc.`tissue`;

DELETE FROM impc.`lacz expression`;

ALTER TABLE impc.`lacz expression` AUTO_INCREMENT = 1;


INSERT IGNORE INTO impc.`lacz expression` (`analysis_id`, `tissue_id`, `lacz_expression_value`)
SELECT
    `analysis_id`,
    `tissue_id`,
    CASE `tissue_name`
        WHEN 'blood'           THEN `lacz_blood`
        WHEN 'brain'           THEN `lacz_brain`
        WHEN 'colon'           THEN `lacz_colon`
        WHEN 'eye'             THEN `lacz_eye`
        WHEN 'heart'           THEN `lacz_heart`
        WHEN 'kidney'          THEN `lacz_kidney`
        WHEN 'liver'           THEN `lacz_liver`
        WHEN 'lung'            THEN `lacz_lung`
        WHEN 'skeletal_muscle' THEN `lacz_skeletal_muscle`
        WHEN 'skin'            THEN `lacz_skin`
        WHEN 'vascular_system' THEN `lacz_vascular_system`
    END AS `lacz_expression_value`
FROM impc.cleaned_data
CROSS JOIN impc.`tissue`
HAVING `lacz_expression_value` IS NOT NULL
   AND `lacz_expression_value` NOT IN ('No data', 'NA');


##loading data into human gene

INSERT IGNORE INTO impc.`human gene` (
    `hgnc_id`,
    `human_gene_symbol`,
    `human_gene_name`,
    `mouse_gene_accession_id`
)
SELECT DISTINCT
    `hgnc_id`,
    NULLIF(`human_gene_symbol`, 'NA'),
    NULLIF(`human_gene_name`, 'NA'),
    `mgi_mouse_gene_id`
FROM impc.disease
WHERE `hgnc_id` LIKE 'HGNC:%'
  AND `mgi_mouse_gene_id` LIKE 'MGI:%';


SELECT 
    -- 1. Total unique valid HGNC + MGI pairs in impc.disease
    (SELECT COUNT(DISTINCT `hgnc_id`, `mgi_mouse_gene_id`) 
     FROM impc.disease 
     WHERE `hgnc_id` LIKE 'HGNC:%' AND `mgi_mouse_gene_id` LIKE 'MGI:%') AS expected_unique_pairs,

    -- 2. How many actually made it into impc.human gene
    (SELECT COUNT(*) FROM impc.`human gene`) AS inserted_rows;

DELETE FROM impc.`human gene`;


INSERT IGNORE INTO impc.`mouse gene` (`mouse_gene_accession_id`, `mouse_gene_symbol`)
SELECT DISTINCT
    `mgi_mouse_gene_id`,
    NULLIF(`mouse_gene_symbol`, 'NA')
FROM impc.disease
WHERE `mgi_mouse_gene_id` LIKE 'MGI:%';


SELECT 
    COUNT(*) AS total_rows,
    COUNT(DISTINCT `mouse_gene_accession_id`) AS unique_mgi_ids,
    COUNT(DISTINCT LOWER(TRIM(`mouse_gene_accession_id`))) AS normalized_unique_ids,
    COUNT(DISTINCT `mouse_gene_symbol`) AS unique_symbols
FROM impc.`mouse gene`;

SELECT 
    COUNT(*) AS total_rows,
    SUM(`mouse_gene_symbol` REGEXP '[<>/|]') AS allele_or_genotype_symbols,
    SUM(`mouse_gene_symbol` IS NULL) AS missing_symbols
FROM impc.`mouse gene`;


INSERT IGNORE INTO impc.`mouse gene product` (
    `mouse_gene_product_id`,
    `mouse_gene_accession_id`,
    `mouse_gene_product_name`,
    `mouse_gene_product_source`
)
SELECT DISTINCT
    `uniprot_id`,
    `mouse_gene_accession_id`,
    `protein_name`,
    `db`
FROM impc.bespoke
JOIN impc.`mouse gene`
  ON `gene_symbol` = `mouse_gene_symbol`
WHERE `db` = 'UniProtKB';


DELETE FROM impc.`go annotation`;

ALTER TABLE impc.`go annotation` AUTO_INCREMENT = 1;


INSERT INTO impc.`go annotation` (
    `mouse_gene_product_id`,
    `go_term_id`,
    `reference_id`,
    `qualifier`,
    `evidence_code`,
    `annotation_date`,
    `assigned_by`
)
SELECT DISTINCT
    `mouse_gene_product_id`,
    `go_term_id`,
    `reference_id`,
    `qualifier`,
    `evidence_code`,
    `date`,
    `assigned_by`
FROM impc.bespoke
JOIN impc.`mouse gene product`
  ON `uniprot_id` = `mouse_gene_product_id`
JOIN impc.`gene ontology term`
  ON `go_id` = `go_term_id`
JOIN impc.`go annotation references`
  ON `reference` = `reference_code`;


SELECT 
    (SELECT COUNT(*) - COUNT(DISTINCT `mouse_gene_product_id`) FROM impc.`mouse gene product`) AS dup_products,
    (SELECT COUNT(*) - COUNT(DISTINCT `go_term_id`) FROM impc.`gene ontology term`) AS dup_go_terms,
    (SELECT COUNT(*) - COUNT(DISTINCT `reference_code`) FROM impc.`go annotation references`) AS dup_references;


SELECT 
    (SELECT COUNT(*) - COUNT(DISTINCT `mouse_gene_product_id`) FROM impc.`mouse gene product`) AS dup_products,
    (SELECT COUNT(*) - COUNT(DISTINCT `go_term_id`) FROM impc.`gene ontology term`) AS dup_go_terms,
    (SELECT COUNT(*) - COUNT(DISTINCT `reference_code`) FROM impc.`go annotation references`) AS dup_references;


SELECT 
    COUNT(*) AS total_rows,
    COUNT(DISTINCT TRIM(REPLACE(REPLACE(`reference_code`, '\r', ''), '\n', ''))) AS true_unique_references
FROM impc.`go annotation references`;



DELETE FROM impc.`go annotation`;

DELETE FROM impc.`go annotation references`;


ALTER TABLE impc.`go annotation references` AUTO_INCREMENT = 1;

ALTER TABLE impc.`go annotation` AUTO_INCREMENT = 1;




-- 2. Load the 4,220 truly unique, clean references
INSERT INTO impc.`go annotation references` (`reference_code`)
SELECT DISTINCT TRIM(REPLACE(REPLACE(`reference`, '\r', ''), '\n', ''))
FROM impc.bespoke
WHERE `reference` IS NOT NULL
  AND TRIM(REPLACE(REPLACE(`reference`, '\r', ''), '\n', '')) NOT IN ('', 'NA');


DELETE FROM impc.`go annotation`;
ALTER TABLE impc.`go annotation` AUTO_INCREMENT = 1;

INSERT INTO impc.`go annotation` (
    `mouse_gene_product_id`,
    `go_term_id`,
    `reference_id`,
    `qualifier`,
    `evidence_code`,
    `annotation_date`,
    `assigned_by`
)
SELECT DISTINCT
    `mouse_gene_product_id`,
    `go_term_id`,
    `reference_id`,
    `qualifier`,
    `evidence_code`,
    `date`,
    `assigned_by`
FROM impc.bespoke
JOIN impc.`mouse gene product`
  ON `uniprot_id` = `mouse_gene_product_id`
JOIN impc.`gene ontology term`
  ON `go_id` = `go_term_id`
JOIN impc.`go annotation references`
  ON TRIM(REPLACE(REPLACE(`reference`, '\r', ''), '\n', '')) = `reference_code`;



INSERT IGNORE INTO impc.`go annotations and extensions` (`annotation_id`, `annotation_extension_id`)
SELECT DISTINCT
    `annotation_id`,
    `annotation_extension_id`
FROM impc.bespoke
JOIN impc.`go annotation`
  ON `uniprot_id` = `mouse_gene_product_id`
 AND `go_id` = `go_term_id`
JOIN impc.`annotation extension`
  ON FIND_IN_SET(`annotation_extension_name`, REPLACE(`extension`, '|', ',')) > 0;



INSERT IGNORE INTO impc.`human gene` (
    `hgnc_id`,
    `human_gene_symbol`,
    `human_gene_name`,
    `mouse_gene_accession_id`
)
SELECT DISTINCT
    `hgnc_id`,
    NULLIF(`human_gene_symbol`, 'NA'),
    NULLIF(`human_gene_name`, 'NA'),
    `mgi_mouse_gene_id`
FROM impc.disease
WHERE `hgnc_id` LIKE 'HGNC:%'
  AND `mgi_mouse_gene_id` LIKE 'MGI:%';



INSERT IGNORE INTO impc.`disease association` (`hgnc_id`, `do_term_id`)
SELECT DISTINCT
    `hgnc_id`,
    `do_id`
FROM impc.disease
JOIN impc.`human gene`
  USING (`hgnc_id`)
WHERE `do_id` LIKE 'DOID:%';




INSERT IGNORE INTO impc.`go_with_from` (`annotation_id`, `with_from_id`)
WITH RECURSIVE split_wf AS (
    SELECT
        `annotation_id`,
        REPLACE(`with_from`, ',', '|') AS `str`
    FROM impc.bespoke
    JOIN impc.`go annotation`
      ON `uniprot_id` = `mouse_gene_product_id`
     AND `go_id` = `go_term_id`
    WHERE `with_from` IS NOT NULL
      AND `with_from` NOT IN ('', 'NA')

    UNION ALL

    SELECT
        `annotation_id`,
        SUBSTRING(`str`, LOCATE('|', `str`) + 1)
    FROM split_wf
    WHERE LOCATE('|', `str`) > 0
)
SELECT DISTINCT
    `annotation_id`,
    SUBSTRING_INDEX(`str`, '|', 1)
FROM split_wf
WHERE SUBSTRING_INDEX(`str`, '|', 1) NOT IN ('', 'NA');



SHOW TABLES IN impc



SELECT 
    (SELECT COUNT(DISTINCT `parameter_stable_id`) FROM impc.`raw analysis data`) AS used_in_raw_analysis,
    (SELECT COUNT(*) FROM impc.`parameter`) AS in_parameter_table,
    (SELECT COUNT(*) 
     FROM impc.`parameter` 
     JOIN impc.`staging_parameter` 
       ON `parameter_stable_id` = `parameter_id`) AS matched_to_staging;



TRUNCATE TABLE impc.`staging_parameter`;


INSERT IGNORE INTO impc.parameter (
    parameter_stable_id,
    parameter_name,
    impc_origin_id,
    parameter_description
)
SELECT 
    TRIM(parameter_stable_id),
    TRIM(parameter_name),
    TRIM(impc_origin_id),
    NULLIF(NULLIF(TRIM(parameter_description), ''), 'NA')
FROM impc.staging_parameter;


SELECT 
    parameter_stable_id, 
    parameter_name, 
    impc_origin_id, 
    parameter_description, 
    COUNT(*) AS duplicate_count
FROM impc.parameter
GROUP BY parameter_stable_id, parameter_name, impc_origin_id, parameter_description
HAVING COUNT(*) > 1;


CREATE TABLE impc.staging_procedure (
    name VARCHAR(255) NULL,
    description TEXT NULL,
    isMandatory VARCHAR(10) NULL,
    impcParameterOrigId INT NULL
);


INSERT IGNORE INTO impc.`procedure` (
    procedure_name,
    procedure_description,
    is_mandatory
)
SELECT DISTINCT
    TRIM(name),
    NULLIF(NULLIF(TRIM(description), ''), 'NA'),
    CASE WHEN UPPER(TRIM(isMandatory)) = 'TRUE' THEN 1 ELSE 0 END
FROM impc.staging_procedure
WHERE TRIM(name) IS NOT NULL AND TRIM(name) <> '';


INSERT IGNORE INTO impc.`parameter and procedure` (parameter_stable_id, procedure_id)
SELECT DISTINCT p.parameter_stable_id, pr.procedure_id
FROM impc.staging_procedure sp
JOIN impc.parameter p ON sp.impcParameterOrigId = p.impc_origin_id
JOIN impc.`procedure` pr ON TRIM(sp.name) = pr.procedure_name;


INSERT IGNORE INTO impc.`parameter and procedure` (parameter_stable_id, procedure_id)
SELECT DISTINCT 
    p.parameter_stable_id, 
    pr.procedure_id
FROM impc.staging_procedure sp
JOIN impc.staging_parameter spm 
    ON CAST(TRIM(REPLACE(REPLACE(sp.impcParameterOrigId, '\r', ''), '\n', '')) AS UNSIGNED)
     = CAST(TRIM(REPLACE(REPLACE(spm.impcParameterOrigId, '\r', ''), '\n', '')) AS UNSIGNED)
JOIN impc.`parameter` p 
    ON REPLACE(REPLACE(REPLACE(TRIM(REPLACE(REPLACE(spm.parameterId, '\r', ''), '\n', '')), '__', '_'), '_00_', '_00'), '_0_', '_0')
     = REPLACE(REPLACE(REPLACE(TRIM(REPLACE(REPLACE(p.parameter_stable_id, '\r', ''), '\n', '')), '__', '_'), '_00_', '_00'), '_0_', '_0')
JOIN impc.`procedure` pr 
    ON TRIM(REPLACE(REPLACE(sp.name, '\r', ''), '\n', '')) 
     = TRIM(REPLACE(REPLACE(pr.procedure_name, '\r', ''), '\n', ''));



SELECT * FROM impc.staging_procedure LIMIT 3;
SELECT * FROM impc.staging_parameter LIMIT 3;



INSERT IGNORE INTO impc.`parameter and procedure` (parameter_stable_id, procedure_id)
SELECT DISTINCT 
    p.parameter_stable_id, 
    pr.procedure_id
FROM impc.staging_procedure sp
JOIN impc.staging_parameter spm 
    ON sp.impcParameterOrigId = spm.impc_origin_id
JOIN impc.`parameter` p 
    ON REPLACE(REPLACE(REPLACE(TRIM(REPLACE(REPLACE(spm.parameter_stable_id, '\r', ''), '\n', '')), '__', '_'), '_00_', '_00'), '_0_', '_0')
     = REPLACE(REPLACE(REPLACE(TRIM(REPLACE(REPLACE(p.parameter_stable_id, '\r', ''), '\n', '')), '__', '_'), '_00_', '_00'), '_0_', '_0')
JOIN impc.`procedure` pr 
    ON TRIM(REPLACE(REPLACE(sp.name, '\r', ''), '\n', '')) 
     = TRIM(REPLACE(REPLACE(pr.procedure_name, '\r', ''), '\n', ''));


SELECT pp.parameter_stable_id, pr.procedure_name
FROM impc.`parameter and procedure` pp
JOIN impc.`procedure` pr ON pp.procedure_id = pr.procedure_id
WHERE pp.parameter_stable_id = 'IMPC_HEM_002_001';



SELECT DISTINCT
    mg.mouse_gene_symbol,
    p.parameter_stable_id,
    p.parameter_name,
    pr.procedure_name
FROM impc.`mouse gene` mg
JOIN impc.`mouse genotype` mgt
    ON mg.mouse_gene_accession_id = mgt.mouse_gene_accession_id
JOIN impc.`raw analysis data` rad 
    ON mgt.mouse_genotype_id = rad.mouse_genotype_id
JOIN impc.`parameter` p
    ON rad.parameter_stable_id = p.parameter_stable_id
LEFT JOIN impc.`parameter and procedure` pp
    ON p.parameter_stable_id = pp.parameter_stable_id
LEFT JOIN impc.`procedure` pr
    ON pp.procedure_id = pr.procedure_id
WHERE mg.mouse_gene_symbol IN ('Clec3b', 'Folh1', 'Enho', 'Zfp616', 'Gna11')
ORDER BY pr.procedure_name DESC, mg.mouse_gene_symbol;







##inserting paramater and prcoedure 


INSERT IGNORE INTO impc_db.`parameter and procedure` (parameter_stable_id, procedure_id)
SELECT DISTINCT 
    p.parameter_stable_id, 
    pr.procedure_id
FROM impc.staging_procedure sp
JOIN impc.staging_parameter spm 
    ON sp.impcParameterOrigId = spm.impc_origin_id
JOIN impc_db.`parameter` p 
    ON REPLACE(REPLACE(REPLACE(TRIM(REPLACE(REPLACE(spm.parameter_stable_id, '\r', ''), '\n', '')), '__', '_'), '_00_', '_00'), '_0_', '_0')
     = REPLACE(REPLACE(REPLACE(TRIM(REPLACE(REPLACE(p.parameter_stable_id, '\r', ''), '\n', '')), '__', '_'), '_00_', '_00'), '_0_', '_0')
JOIN impc_db.`procedure` pr 
    ON TRIM(REPLACE(REPLACE(sp.name, '\r', ''), '\n', '')) 
     = TRIM(REPLACE(REPLACE(pr.procedure_name, '\r', ''), '\n', ''));






SHOW CREATE TABLE impc.`query gene`;


SHOW CREATE TABLE impc.`parameter and procedure`;


DESCRIBE impc.parameter;


SELECT 
    mouse_gene_symbol, 
    mouse_gene_accession_id
FROM impc.`mouse gene`
WHERE LOWER(TRIM(mouse_gene_symbol)) IN ('zfp616', 'gna11', 'enho', 'folh1', 'clec3b');


INSERT IGNORE INTO impc.`query gene` (query_gene_name, mouse_gene_accession_id)
SELECT DISTINCT 
    TRIM(mouse_gene_symbol), 
    TRIM(mouse_gene_accession_id)
FROM impc.`mouse gene`
WHERE LOWER(TRIM(mouse_gene_symbol)) IN ('zfp616', 'gna11', 'enho', 'folh1', 'clec3b');


ALTER TABLE impc.`query gene`
DROP COLUMN `Zfp616`;


DESCRIBE impc.`group`;




INSERT IGNORE INTO impc.`group` (`group_name`)
VALUES 
    ('weight'),
    ('brain'),
    ('images'),
    ('blood'),
    ('cardiovascular'),
    ('eye_vision'),
    ('hearing'),
    ('grip strength');

SELECT `parameter_stable_id`, `parameter_name`
FROM impc.`parameter`
ORDER BY `parameter_stable_id`;





INSERT IGNORE INTO impc.`parameter group` (`parameter_stable_id`, `group_id`)
SELECT DISTINCT
    `parameter_stable_id`,
    `group_id`
FROM impc.`parameter`
JOIN impc.`group`
  ON (`group_name` = 'grip strength'  AND `parameter_name` REGEXP 'grip')
  OR (`group_name` = 'weight'         AND `parameter_name` REGEXP 'weight|mass|bmc|lean|fat')
  OR (`group_name` = 'blood'          AND `parameter_name` REGEXP 'blood|glucose|insulin|cholesterol|triglyceride|albumin|bilirubin|creatinine|urea|platelet|hemoglobin|hematocrit|leukocyte|cell count|neutrophil|lymphocyte|monocyte|eosinophil|basophil|iron|ferritin|transferrin|calcium|potassium|sodium|chloride|phosphorus|magnesium|amylase|lipase|aminotransferase|phosphatase|dehydrogenase|kinase|uric|fructosamine|hba1c|thyroxine')
  OR (`group_name` = 'cardiovascular' AND `parameter_name` REGEXP 'heart|cardio|aort|vascular|atrium|ventricle|qt|rr|pq|pr|qrs|st|hrv|ejection|stroke volume|fractional shortening|ecg|pulse')
  OR (`group_name` = 'eye_vision'     AND `parameter_name` REGEXP 'eye|retina|cornea|lens|pupil|iris|optic|eyelid|fundus|vitreous|lacrimation|ophthalmoscop|slit lamp|scheimpflug|oct')
  OR (`group_name` = 'hearing'        AND `parameter_name` REGEXP 'abr|khz|hearing|startle|preyer|cochlea|auditory|sound|tone|click|pre-pulse|ppi')
  OR (`group_name` = 'brain'          AND `parameter_name` REGEXP 'brain|cerebell|hippocamp|cortex|striat|hypothalam|thalam|olfactory|pons|medulla|spinal|neural|nerve|behavior|tremor|locomotor|freeze|freezing|alternation|rotarod|light side|dark side|side changes|arena|rearing|rears|gait|startle|arousal|vocalization|aggression|head bobbing|righting|grasp|trunk curl')
  OR (`group_name` = 'images'         AND `parameter_name` REGEXP 'image|xray|x-ray|scan|waveform|lacz|b-scan|vip|screenshot|reconstruction');



ALTER TABLE impc. `mouse genotype`
ADD COLUMN mgi_genotype_id VARCHAR(30) UNIQUE;



ALTER TABLE impc.`mouse genotype` DROP COLUMN mgi_genotype_id;


CREATE TABLE impc.`mouse models` (
  mgi_genotype_id VARCHAR(30) PRIMARY KEY
);




INSERT IGNORE INTO impc.`mouse models` (mgi_genotype_id)
WITH RECURSIVE split_ids AS (
  SELECT
    TRIM(REPLACE(SUBSTRING_INDEX(mouse_genotype_ids, '|', 1), '\r', '')) AS mgi_genotype_id,
    IF(LOCATE('|', mouse_genotype_ids) > 0, SUBSTRING(mouse_genotype_ids, LOCATE('|', mouse_genotype_ids) + 1), '') AS rest
  FROM impc.disease
  WHERE mouse_genotype_ids IS NOT NULL AND TRIM(REPLACE(mouse_genotype_ids, '\r', '')) <> ''

  UNION ALL

  SELECT
    TRIM(REPLACE(SUBSTRING_INDEX(rest, '|', 1), '\r', '')),
    IF(LOCATE('|', rest) > 0, SUBSTRING(rest, LOCATE('|', rest) + 1), '')
  FROM split_ids
  WHERE TRIM(REPLACE(rest, '\r', '')) <> ''
)
SELECT DISTINCT mgi_genotype_id
FROM split_ids
WHERE mgi_genotype_id <> '';

USE impc;

CREATE TABLE IF NOT EXISTS impc.`disease and mouse models` (
  do_term_id CHAR(12) NOT NULL,
  mgi_genotype_id VARCHAR(30) NOT NULL,
  PRIMARY KEY (do_term_id, mgi_genotype_id),
  FOREIGN KEY (do_term_id) REFERENCES impc.`disease ontology term`(do_term_id),
  FOREIGN KEY (mgi_genotype_id) REFERENCES impc.`mouse models`(mgi_genotype_id)
);





##inserting data into disease and mouse models d


INSERT IGNORE INTO impc.`disease and mouse models` (do_term_id, mgi_genotype_id)
SELECT DISTINCT
  TRIM(REPLACE(s.do_id, '\r', '')),
  TRIM(REPLACE(j.gid, '\r', ''))
FROM impc.disease s
JOIN JSON_TABLE(
  CONCAT('["', REPLACE(TRIM(REPLACE(s.mouse_genotype_ids, '\r', '')), '|', '","'), '"]'),
  '$[*]' COLUMNS (gid VARCHAR(30) PATH '$')
) j
WHERE s.do_id IS NOT NULL
  AND s.mouse_genotype_ids IS NOT NULL
  AND TRIM(s.mouse_genotype_ids) <> ''
  AND TRIM(j.gid) <> '';



ALTER TABLE impc_db.`mouse gene product`
DROP COLUMN `mouse_gene_product_source`;

