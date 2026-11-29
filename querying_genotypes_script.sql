
## Parameter and parameter groups were used for genotypes 
## Pvalues achieved 

SELECT 
    mg.mouse_gene_symbol, 
    p.parameter_name, 
    g.group_name,
    rad.pvalue
FROM impc_db.`mouse gene` mg
JOIN impc_db.`mouse genotype` mgt
    ON mg.mouse_gene_accession_id = mgt.mouse_gene_accession_id
JOIN impc_db.`raw analysis data` rad 
    ON mgt.mouse_genotype_id = rad.mouse_genotype_id
JOIN impc_db.`parameter` p
    ON rad.parameter_stable_id = p.parameter_stable_id
LEFT JOIN impc_db.`parameter group` pg 
    ON p.parameter_stable_id = pg.parameter_stable_id
LEFT JOIN impc_db.`group` g
    ON pg.group_id = g.group_id
WHERE mg.mouse_gene_symbol IN ('Clec3b', 'Folh1', 'Enho', 'Zfp616', 'Gna11');


##Linked to disease 
SELECT 
   	mg.mouse_gene_symbol, 
    dot.do_term_name
FROM impc_db.`mouse gene` mg
LEFT JOIN impc_db.`human gene` hg 
    ON mg.mouse_gene_accession_id = hg.mouse_gene_accession_id
LEFT JOIN impc_db.`disease association` da
    ON hg.hgnc_id = da.hgnc_id
LEFT JOIN impc_db.`disease ontology term` dot
    ON da.do_term_id = dot.do_term_id 
WHERE mg.mouse_gene_symbol IN ('Clec3b', 'Folh1', 'Enho', 'Zfp616', 'Gna11');



## Procedure paramaters belonging to 

SELECT 
   	mg.mouse_gene_symbol, 
   	p.parameter_stable_id,
   	p.parameter_name,
   	pr.procedure_name 
FROM impc_db.`mouse gene` mg
JOIN impc_db.`mouse genotype` mgt
    ON mg.mouse_gene_accession_id = mgt.mouse_gene_accession_id
JOIN impc_db.`raw analysis data` rad 
    ON mgt.mouse_genotype_id = rad.mouse_genotype_id
JOIN impc_db.`parameter` p
    ON rad.parameter_stable_id = p.parameter_stable_id
LEFT JOIN impc_db.`parameter and procedure` pp
    ON REPLACE(p.parameter_stable_id, '_00_', '_00') = pp.parameter_stable_id
LEFT JOIN impc_db.`procedure` pr
    ON pp.procedure_id = pr.procedure_id
WHERE mg.mouse_gene_symbol IN ('Clec3b', 'Folh1', 'Enho', 'Zfp616', 'Gna11');




##bespoke task 

SELECT 
   	mg.mouse_gene_symbol, 
   	mgp.mouse_gene_product_name,
   	go.go_term_id, 
   	got.go_aspect
FROM impc_db.`mouse gene` mg
JOIN impc_db.`mouse gene product` mgp
    ON mg.mouse_gene_accession_id = mgp.mouse_gene_accession_id
JOIN impc_db.`go annotation` go
    ON mgp.mouse_gene_product_id = go.mouse_gene_product_id
JOIN impc_db.`gene ontology term` got
    ON go.go_term_id = got.go_term_id
WHERE mg.mouse_gene_symbol IN ('Clec3b', 'Folh1', 'Enho', 'Zfp616', 'Gna11');




# significant phenotypes 
SELECT 
    mg.mouse_gene_symbol, 
    p.parameter_name, 
    rad.pvalue
FROM impc_db.`mouse gene` mg
JOIN impc_db.`mouse genotype` mgt
    ON mg.mouse_gene_accession_id = mgt.mouse_gene_accession_id
JOIN impc_db.`raw analysis data` rad 
    ON mgt.mouse_genotype_id = rad.mouse_genotype_id
JOIN impc_db.`parameter` p
    ON rad.parameter_stable_id = p.parameter_stable_id
LEFT JOIN impc_db.`parameter group` pg 
    ON p.parameter_stable_id = pg.parameter_stable_id
LEFT JOIN impc_db.`group` g
    ON pg.group_id = g.group_id
WHERE mg.mouse_gene_symbol IN ('Clec3b', 'Folh1', 'Enho', 'Zfp616', 'Gna11') and rad.pvalue > 0 and rad.pvalue < 0.05;
































































